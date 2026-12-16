#!/usr/bin/env python3
"""tests/dupes/model.py DUPES SEED - build a random tree full of traps,
run `dupes -p` with some options, and compare its groups (and their order)
with what Python computes from the files' bytes. Exit 1 on a difference."""
import fnmatch, os, random, shutil, stat, subprocess, sys, tempfile

dupes, seed = sys.argv[1], int(sys.argv[2])
R = random.Random(seed)
root = tempfile.mkdtemp(prefix=f"dupes{seed}-", dir=os.environ.get("TMPDIR"))
try:
    # ---- the tree --------------------------------------------------------
    dirs = [root]
    for _ in range(R.randint(3, 12)):
        parent = R.choice(dirs)
        name = R.choice(["d", "sub dir", "ünï", ".hidden", "x"]) + str(R.randint(0, 99))
        p = os.path.join(parent, name)
        if not os.path.exists(p):
            os.mkdir(p); dirs.append(p)
    contents = []
    for _ in range(R.randint(3, 10)):               # content "classes"
        size = R.choice([0, 1, 7, 100, 4095, 4096, 4097, 9000, 70000, R.randint(0, 200000)])
        contents.append(bytes(R.randint(0, 255) for _ in range(min(size, 3000))) * (size // 3000 + 1))
    contents = [c[:len(c)] for c in contents]
    files = []
    for i in range(R.randint(10, 60)):
        d = R.choice(dirs)
        name = R.choice(["f", "file ", "IMG_", ".dot", "naïve", "a*b"]) + str(i) + R.choice(["", ".jpg", ".txt"])
        p = os.path.join(d, name)
        kind = R.random()
        data = R.choice(contents)
        if kind < 0.15 and data:                     # same size, last byte differs
            data = data[:-1] + bytes([(data[-1] + 1) % 256])
        elif kind < 0.25 and len(data) > 4096:       # same first 4 KiB, then differs
            data = data[:5000] + bytes([1]) + data[5001:] if len(data) > 5001 else data[:-1] + b"\x00"
        with open(p, "wb") as f:
            f.write(data)
        files.append(p)
    for _ in range(R.randint(0, 4)):                 # hard links
        src = R.choice(files)
        p = src + ".hl"
        if not os.path.exists(p):
            os.link(src, p); files.append(p)
    for _ in range(R.randint(0, 3)):                 # symbolic links: never followed
        src = R.choice(files)
        p = os.path.join(R.choice(dirs), "link" + str(R.randint(0, 999)))
        if not os.path.lexists(p):
            os.symlink(src, p)
    unreadable = None
    if os.geteuid() != 0 and R.random() < 0.5:       # an unreadable file
        unreadable = R.choice(files)
        os.chmod(unreadable, 0)

    # ---- the options -------------------------------------------------------
    opts, mn, glob, hidden, depth = [], 1, None, False, None
    r = R.random()
    if r < 0.2: opts += ["-z"]; mn = 0
    elif r < 0.35: mn = R.choice([2, 4097, 50000]); opts += ["-m", str(mn)]
    if R.random() < 0.2: glob = R.choice(["*.jpg", "IMG_*", "f?", "*[0-5]*"]); opts += ["-n", glob]
    if R.random() < 0.3: hidden = True; opts += ["-s"]
    if R.random() < 0.2: depth = R.randint(0, 2); opts += ["-d", str(depth)]

    # ---- the model ---------------------------------------------------------
    found = []                                       # (path bytes, stat)
    def walk(d, level):
        for e in os.scandir(d):
            if hidden and e.name.startswith("."):
                continue
            st = os.lstat(e.path)
            if stat.S_ISDIR(st.st_mode):
                if depth is None or level + 1 <= depth:
                    walk(e.path, level + 1)
            elif stat.S_ISREG(st.st_mode):
                if glob and not fnmatch.fnmatchcase(e.name, glob): continue
                if st.st_size < mn: continue
                found.append((os.fsencode(e.path), st))
    walk(root, 0)
    byino = {}
    for p, st in sorted(found):
        byino.setdefault((st.st_dev, st.st_ino), []).append((p, st))
    groups = {}
    for (dev, ino), names in byino.items():
        p, st = names[0]                             # the first name, by bytes
        if unreadable and os.fsencode(unreadable) in [n for n, _ in names]:
            continue
        with open(p, "rb") as f:
            data = f.read()
        groups.setdefault(data, []).append(p)
    out = []
    gs = [sorted(v) for v in groups.values() if len(v) >= 2]
    gs.sort(key=lambda g: (-(os.path.getsize(g[0]) * (len(g) - 1)), g[0]))
    for i, g in enumerate(gs, 1):
        for p in g:
            out.append(b"%d %d " % (i, os.path.getsize(p)) + p)
    expected = b"\n".join(out) + (b"\n" if out else b"")

    res = subprocess.run([dupes, "-p", *opts, root], capture_output=True)
    want_status = 1 if (unreadable and os.fsencode(unreadable) in [p for p, _ in found]) else 0
    ok = res.stdout == expected and res.returncode == want_status
    if not ok:
        print(f"seed {seed}: options {opts}, exit {res.returncode} (want {want_status})")
        import difflib
        for l in difflib.unified_diff(expected.decode(errors="replace").split("\n"),
                                      res.stdout.decode(errors="replace").split("\n"), "model", "dupes", lineterm="", n=1):
            print(l)
        print(res.stderr.decode(errors="replace")[:500])
        sys.exit(1)
finally:
    for dp, dn, fn in os.walk(root):
        for n in dn + fn:
            q = os.path.join(dp, n)
            if not os.path.islink(q):
                try: os.chmod(q, 0o700)
                except OSError: pass
    shutil.rmtree(root)
