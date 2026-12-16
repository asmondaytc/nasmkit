#!/usr/bin/env python3
"""dir_model.py - models and test data for dir.inc and apps/ff (tests/checks/dir.sh)

  dir_model.py tree ROOT          build the test tree under ROOT (see below)
  dir_model.py deep ROOT          a chain of directories longer than PATH_MAX
  dir_model.py glob SEED N OUT    N random patterns: OUT.in for dir_test glob,
                                  OUT.want from glibc's fnmatch (what find -name
                                  uses) and OUT.py from Python's fnmatch
  dir_model.py path SEED N OUT    random paths: OUT.in, OUT.want (os.path)
  dir_model.py walk ROOT STOP SKIP   what dir_test walk must print (sorted)
  dir_model.py list DIR           what dir_test list must print (sorted)
  dir_model.py stat PATH...       what dir_test stat must print
"""
import ctypes, fnmatch, locale, os, random, stat, sys

PATH_MAX = 4096


def dtype(mode):
    return stat.S_IFMT(mode) >> 12


def tree(root):
    os.makedirs(root)
    j = lambda *p: os.path.join(root, *p)
    for d in ["src/lib/deep/er", "src/empty", "docs/sub dir", "with space", ".hidden/x",
              "big", "skipme/inner", "locked", "-dash", "ünï"]:
        os.makedirs(j(d), exist_ok=True)
    files = {"src/main.asm": 120, "src/lib/str.asm": 5000, "src/lib/deep/er/x.txt": 0,
             "docs/a.md": 1, "docs/b.MD": 2, "docs/sub dir/c d.txt": 100, "docs/sub dir/[x].txt": 101,
             "with space/file name.txt": 99, ".hidden/x/.secret": 7, "skipme/inner/y.txt": 3,
             "star*name": 4, "q?mark": 5, "back\\slash": 6, "a.tar.gz": 1024, "-dash/-f": 1025,
             "ünï/ça.txt": 10, "locked/inside.txt": 8, "README": 4096, ".bashrc": 3}
    for f, n in files.items():
        with open(j(f), "wb") as fh:
            fh.write(b"x" * n)
    for i in range(3000):                  # more than one getdents64 batch
        with open(j("big", f"file{i:05d}.dat"), "wb") as fh:
            fh.write(b"y" * (i % 7))
    os.symlink(".", j("loop"))             # a symlink loop
    os.symlink("b-link", j("a-link"))      # two links pointing at each other
    os.symlink("a-link", j("b-link"))
    os.symlink("nowhere", j("dangling"))
    os.symlink("src", j("src-link"))       # a link to a directory: not followed
    os.mkfifo(j("pipe"))
    os.chmod(j("locked"), 0)               # unreadable


def deep(root):
    """dir/dir/... until the path is well past PATH_MAX (made with chdir,
    since mkdir on a long path fails)."""
    os.makedirs(root)
    here = os.getcwd()
    os.chdir(root)
    name = "d" * 60
    for i in range(80):                    # 80 * 61 = 4880 bytes
        os.mkdir(name)
        os.chdir(name)
        open("f", "w").close()
    os.chdir(here)


def glob_cases(seed, n, out):
    locale.setlocale(locale.LC_ALL, "C")
    libc = ctypes.CDLL(None)
    libc.fnmatch.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int]
    rnd = random.Random(seed)
    cases = []
    for i in range(n):
        if i % 2:   # anything, including broken sets and escapes
            p = "".join(rnd.choice("ab*?[]!^-\\c") for _ in range(rnd.randint(0, 9)))
        else:       # well-formed patterns, where Python's fnmatch agrees too
            parts = []
            for _ in range(rnd.randint(0, 6)):
                k = rnd.random()
                if k < 0.2: parts.append("*")
                elif k < 0.35: parts.append("?")
                elif k < 0.55:
                    body = "".join(rnd.choice("abcx.") for _ in range(rnd.randint(1, 3)))
                    if rnd.random() < 0.3: body = rnd.choice("ab") + "-" + rnd.choice("cx")
                    parts.append("[" + ("!" if rnd.random() < 0.3 else "") + body + "]")
                else: parts.append(rnd.choice("abcx."))
            p = "".join(parts)
        s = "".join(rnd.choice("abcx.[]!^-\\*?") for _ in range(rnd.randint(0, 8)))
        if rnd.random() < 0.4:              # follow the pattern so matches are common
            s = "".join(c if c not in "*?[]!^\\" else rnd.choice("abx") for c in p)
        cases.append((p, s))
    with open(out + ".in", "w") as f:
        f.writelines(f"{p}\t{s}\n" for p, s in cases)
    with open(out + ".want", "w") as f:
        f.writelines("%d\n" % (libc.fnmatch(p.encode(), s.encode(), 0) == 0) for p, s in cases)
    with open(out + ".py", "w") as f:       # "-" where Python is not a model
        for i, (p, s) in enumerate(cases):
            f.write("%d\n" % fnmatch.fnmatchcase(s, p) if i % 2 == 0 else "-\n")


def join(a, b, size):
    full = (a + ("" if a.endswith("/") else "/") + b.lstrip("/")) if a else b
    return len(full), full[:max(size - 1, 0)]


def path_cases(seed, n, out):
    rnd = random.Random(seed)
    word = lambda: "".join(rnd.choice("ab/./.x") for _ in range(rnd.randint(0, 9)))
    cases = [(word(), word(), rnd.randint(0, 14)) for _ in range(n)]
    cases += [("/", "etc", 10), ("", "", 5), ("a", "", 5), ("", "/x", 5), ("//", "//", 9),
              (".bashrc", "x", 100), ("..", ".", 1), ("a.b.", "c", 2)]
    with open(out + ".in", "w") as f:
        f.writelines(f"{a}\t{b}\t{size}\n" for a, b, size in cases)
    with open(out + ".want", "w") as f:
        for a, b, size in cases:
            jn, js = join(a, b, size)
            d = os.path.dirname(a)
            ds = d[:max(size - 1, 0)]       # SIZE 0: nothing written (dir_test empties it first)
            f.write(f"{jn}:{js}|{os.path.basename(a)}|{len(d)}:{ds}|{os.path.splitext(a)[1]}\n")


def walk(root, stop, skip):
    """Lines of dir_test walk, for a tree where nothing stops the walk."""
    out = []
    def visit(path, depth):
        try:
            st = os.lstat(path)
        except OSError as e:
            out.append(f"{depth} E{e.errno} {path}")
            return
        t = dtype(st.st_mode)
        out.append(f"{depth} {t} {path}")
        if t != 4 or os.path.basename(path) == skip:
            return
        try:
            names = os.listdir(path)
        except OSError as e:
            out.append(f"{depth} E{e.errno} {path}")
            return
        for n in names:
            child = (path if path.endswith("/") else path + "/") + n
            if len(child.encode()) >= PATH_MAX:
                out.append(f"{depth} E36 {path}")    # ENAMETOOLONG
                continue
            visit(child, depth + 1)
    visit(root, 0)
    return out


def main():
    cmd = sys.argv[1]
    if cmd == "tree":
        tree(sys.argv[2])
    elif cmd == "deep":
        deep(sys.argv[2])
    elif cmd == "glob":
        glob_cases(int(sys.argv[2]), int(sys.argv[3]), sys.argv[4])
    elif cmd == "path":
        path_cases(int(sys.argv[2]), int(sys.argv[3]), sys.argv[4])
    elif cmd == "walk":
        lines = walk(sys.argv[2], sys.argv[3], sys.argv[4])
        print("\n".join(sorted(lines)))
        print(f"result 0 errors {sum(1 for l in lines if l.split(' ')[1].startswith('E'))}")
    elif cmd == "list":
        d = sys.argv[2]
        print("\n".join(sorted(f"{dtype(os.lstat(os.path.join(d, n)).st_mode)} {n}" for n in os.listdir(d))))
    elif cmd == "stat":
        for p in sys.argv[2:]:
            try:
                t = dtype(os.lstat(p).st_mode)
            except OSError as e:
                print(f"{-e.errno} {-e.errno} 0"); continue
            try:
                st = os.stat(p); size, isdir = st.st_size, int(stat.S_ISDIR(st.st_mode))
            except OSError as e:
                size, isdir = -e.errno, 0
            print(f"{t} {size} {isdir}")


main()
