#!/usr/bin/env python3
"""tests/nkdu/model.py NKDU SEED - build a random tree (sparse files, hard
links inside and across directories, symbolic links to files and
directories, hidden names, odd names, sometimes an unreadable directory),
run `nkdu -o -` with random options (-a, --apparent-size, -s, -e, -j) and
compare the report, the error lines and the exit status with what Python
computes with os.lstat. Exit 1 on a difference.

The rules the model encodes (the same as nkdu's documentation):
  size = st_blocks * 512 (or st_size with --apparent-size) of the entry
         itself, plus everything below it for a directory;
  items = entries below a directory (any kind), 0 for a file;
  a file with several names counts its size once: under the name whose
         path is smallest (byte order); the others count 0;
  symbolic links are counted (lstat), never followed;
  -s leaves out names starting with '.', -e GLOB names matching GLOB
         (fnmatch on the name): neither counted nor entered;
  an unreadable directory: its own size, 0 items, "nkdu: PATH: reason" on
         stderr, exit status 1;
  report: one line per directory (with -a every entry), "size\\titems\\tpath",
         biggest first, then by path."""
import fnmatch, os, random, shutil, stat, subprocess, sys, tempfile

nkdu, seed = sys.argv[1], int(sys.argv[2])
R = random.Random(seed)
base = tempfile.mkdtemp(prefix=f"nkdu{seed}-", dir=os.environ.get("TMPDIR"))
root = os.path.join(base, R.choice(["t", "tree dir", "ünï"]))
os.mkdir(root)
locked = None
try:
    # ---- the tree --------------------------------------------------------
    dirs = [root]
    for _ in range(R.randint(2, 14)):
        parent = R.choice(dirs)
        p = os.path.join(parent, R.choice(["d", "sub dir", "ünï", ".hidden", "x", "node_modules", "日本"]) + str(R.randint(0, 9)))
        if not os.path.exists(p):
            os.mkdir(p); dirs.append(p)
    files = []
    for i in range(R.randint(5, 50)):
        p = os.path.join(R.choice(dirs), R.choice(["f", "file ", ".dot", "naïve", "a.o", "x"]) + str(i) + R.choice(["", ".o", ".txt"]))
        with open(p, "wb") as f:
            k = R.random()
            if k < 0.2:
                f.truncate(R.choice([1, 5000, 1 << 20, 3 << 20]))     # sparse: few blocks
            else:
                f.write(os.urandom(R.choice([0, 1, 511, 512, 4095, 4096, 4097, 10000, R.randint(0, 300000)])))
        files.append(p)
    for _ in range(R.randint(0, 6)):                 # hard links, often in other dirs
        src = R.choice(files)
        p = os.path.join(R.choice(dirs), "hl" + str(R.randint(0, 999)))
        if not os.path.exists(p):
            os.link(src, p); files.append(p)
    for _ in range(R.randint(0, 4)):                 # symbolic links: never followed
        p = os.path.join(R.choice(dirs), "link" + str(R.randint(0, 999)))
        if not os.path.lexists(p):
            os.symlink(R.choice(files + dirs + ["/", "nowhere", ".."]), p)
    if os.geteuid() != 0 and len(dirs) > 1 and R.random() < 0.3:
        locked = R.choice(dirs[1:])
        os.chmod(locked, 0)

    # ---- the options -------------------------------------------------------
    opts, show_all, apparent, hidden, globs = [], False, False, False, []
    if R.random() < 0.5: show_all = True; opts += ["-a"]
    if R.random() < 0.4: apparent = True; opts += ["--apparent-size"]
    if R.random() < 0.3: hidden = True; opts += ["-s"]
    for _ in range(R.choice([0, 0, 1, 2])):
        g = R.choice(["*.o", "d?", "*[0-3]", "x*", "node_modules*", ".h*", "hl*", "*.txt"])
        globs.append(g); opts += ["-e", g]
    opts += R.choice([[], ["-j", "1"], ["-j", "2"], ["--jobs=3"]])

    # ---- the model ---------------------------------------------------------
    broot = os.fsencode(root)
    rows = {}            # path -> [own size, items, is_dir]
    kids = {}            # path -> children paths
    links = {}           # (dev, ino) -> paths
    errs = []

    def join(d, n):
        return d + n if d.endswith(b"/") else d + b"/" + n

    def visit(path, st):
        size = st.st_size if apparent else st.st_blocks * 512
        isdir = stat.S_ISDIR(st.st_mode)
        rows[path] = [size, 0, isdir]
        if not isdir and st.st_nlink > 1:
            links.setdefault((st.st_dev, st.st_ino), []).append(path)
        if isdir:
            kids[path] = []
            try:
                names = os.listdir(path)
            except OSError as e:
                errs.append(b"nkdu: " + path + b": " + os.fsencode(os.strerror(e.errno)))
                return
            for n in names:
                if hidden and n.startswith(b"."): continue
                if any(fnmatch.fnmatchcase(n, os.fsencode(g)) for g in globs): continue
                p = join(path, n)
                kids[path].append(p)
                visit(p, os.lstat(p))

    visit(broot, os.lstat(broot))
    for paths in links.values():                     # one name keeps the size
        for p in sorted(paths)[1:]:
            rows[p][0] = 0

    def total(p):
        s, n = rows[p][0], 0
        for k in kids.get(p, []):
            ks, kn = total(k)
            s += ks; n += kn + 1
        rows[p][0], rows[p][1] = s, n
        return s, n

    total(broot)
    want = sorted(((v[0], v[1], p) for p, v in rows.items() if v[2] or show_all), key=lambda r: (-r[0], r[2]))
    want = b"".join(b"%d\t%d\t%s\n" % r for r in want)

    # ---- nkdu --------------------------------------------------------------
    r = subprocess.run([nkdu, *opts, "-o", "-", root], capture_output=True, timeout=60)
    problems = []
    if r.stdout != want:
        import difflib
        d = difflib.unified_diff(want.decode(errors="replace").splitlines(), r.stdout.decode(errors="replace").splitlines(), "model", "nkdu", lineterm="")
        problems.append("report differs:\n" + "\n".join(list(d)[:30]))
    if sorted(r.stderr.splitlines()) != sorted(errs):
        problems.append(f"errors: want {errs}, got {r.stderr.splitlines()}")
    if r.returncode != (1 if errs else 0):
        problems.append(f"exit status {r.returncode}, want {1 if errs else 0}")
    if problems:
        print(f"seed {seed}: nkdu {' '.join(opts)} {root}")
        for p in problems: print("  " + p)
        sys.exit(1)
finally:
    if locked: os.chmod(locked, 0o700)
    shutil.rmtree(base, ignore_errors=True)
