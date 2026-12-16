#!/usr/bin/env python3
"""tests/dupes/model.py DUPES SEED [report|delete|link] - build a random
tree full of traps, run dupes with some options, and compare with what
Python computes from the files' bytes. Exit 1 on a difference.
  report: `dupes -p`: the groups and their order
  delete: `dupes -D --yes -k RULE`: in each group the right file is kept
          (all its names), every name of the other copies is gone, and
          nothing else changed
  link:   `dupes -L --yes`: every name is still there with the same bytes,
          and the names of each group are now one file (one inode)"""
import fnmatch, os, random, shutil, stat, subprocess, sys, tempfile

dupes, seed = sys.argv[1], int(sys.argv[2])
mode = sys.argv[3] if len(sys.argv) > 3 else "report"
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
    if mode == "report" and os.geteuid() != 0 and R.random() < 0.5:   # an unreadable file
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

    if mode != "report":
        # snapshot every name: (bytes hash, inode)
        import hashlib
        def snap():
            out = {}
            for dp, dn, fn in os.walk(root):
                for n in fn:
                    q = os.path.join(dp, n)
                    if os.path.islink(q):
                        out[q] = ("symlink", os.readlink(q)); continue
                    out[q] = (hashlib.sha256(open(q, "rb").read()).hexdigest(), os.lstat(q).st_ino)
            return out
        before = snap()
        before_mt = {f: os.lstat(f).st_mtime_ns for g in gs for f in g}
        # every name of every first name, from the scan-time stats
        names_of = {}
        for g in gs:
            for first in g:
                st = os.lstat(first)
                names_of[first] = sorted(n for n, s2 in found if (s2.st_dev, s2.st_ino) == (st.st_dev, st.st_ino))
        rule = R.choice(["oldest", "newest", "shortest", "first"])
        args = [dupes, "-D" if mode == "delete" else "-L", "--yes", "-k", rule, *opts, root]
        res = subprocess.run(args, capture_output=True, stdin=subprocess.DEVNULL)
        after = snap()
        problems = []
        def mt(pth): st = os.lstat(pth); return (st.st_mtime_ns,)
        ingroup = set()
        for g in gs:                                  # g: first names (bytes), by path
            names = {first: names_of[first] for first in g}
            if mode == "delete":
                keep = None
                cands = list(g)
                if rule == "oldest":   keep = min(cands, key=lambda f: (before_mt[f], cands.index(f)))
                elif rule == "newest": keep = min(cands, key=lambda f: (-before_mt[f], cands.index(f)))
                elif rule == "shortest": keep = min(cands, key=lambda f: (len(f), cands.index(f)))
                else: keep = cands[0]
            for first, ns in names.items():
                for n in ns:
                    ingroup.add(os.fsdecode(n))
                    there = os.fsdecode(n) in after
                    if mode == "delete":
                        if first == keep and not there: problems.append(f"kept file's name gone: {n}")
                        if first != keep and there: problems.append(f"copy not deleted: {n}")
                    else:
                        if not there: problems.append(f"-L lost a name: {n}")
            if mode == "link":
                inos = {after[os.fsdecode(n)][1] for ns in names.values() for n in ns if os.fsdecode(n) in after}
                if len(inos) != 1: problems.append(f"-L: group not one file: {g}")
        for q, v in before.items():                   # everything else unchanged
            if q in ingroup: 
                if q in after and after[q][0] != v[0]: problems.append(f"contents changed: {q}")
                continue
            if after.get(q) != v: problems.append(f"untouched file changed: {q}")
        if res.returncode != 0: problems.append(f"exit status {res.returncode}")
        if problems:
            print(f"seed {seed} {mode} -k {rule} {opts}:"); print("\n".join(problems[:10]))
            print(res.stdout.decode(errors="replace")[-1500:]); print(res.stderr.decode(errors="replace")[:500])
            sys.exit(1)
        sys.exit(0)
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
