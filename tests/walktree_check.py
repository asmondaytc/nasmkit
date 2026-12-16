"""Check dir_walk / dir_walk_parallel's entry (NkWalkEntry), WALK_POST and
remove_tree on a random tree, against a model made with os.lstat.

    python3 -I tests/walktree_check.py BIN SEED WORKDIR

BIN is tests/build/walktree_test. Makes WORKDIR/SEED/{tree,outside}: a
random tree with files, empty and deep directories, fifos, hard links and
symbolic links (to files and directories outside the tree, inside it,
dangling) and, when not run as root, unreadable (000) and read-only (555)
directories. Then:
  - walks it with dir_walk and dir_walk_parallel on 1, 4 and all threads,
    with and without WALK_POST (and once with a SKIP name), and checks
    every call: the entries reported, the name and dirfd (the same inode
    as the path), the parent's data, the data in after and error calls,
    and the order rules of the after calls;
  - removes it with remove_tree and checks what is left, the result and
    the count, and that nothing outside (what the links point to) changed.
Prints nothing when all is right; else what is wrong. Exit status 1 then.
"""
import os, random, stat, subprocess, sys

BIN, SEED, WORK = sys.argv[1], int(sys.argv[2]), sys.argv[3]
rnd = random.Random(SEED)
ROOTUSER = os.getuid() == 0
PERMS = not ROOTUSER and SEED % 2 == 0          # half the trees: 000 / 555
base = os.path.join(WORK, str(SEED))
top = os.path.join(base, "tree")
out = os.path.join(base, "outside")
errors = []

def err(msg):
    errors.append("seed %d: %s" % (SEED, msg))

# ---------------------------------------------------------------- the tree
os.makedirs(out)
os.makedirs(os.path.join(out, "odir", "deeper"))
for p, data in (("of1", b"outside one\n"), ("of2", b"x" * 5000), ("odir/f", b"in odir"), ("odir/deeper/g", b"g")):
    with open(os.path.join(out, p), "wb") as f:
        f.write(data)

def snapshot(d):
    s = {}
    for dp, dns, fns in os.walk(d):
        for n in dns + fns:
            p = os.path.join(dp, n)
            st = os.lstat(p)
            s[p] = (stat.S_IFMT(st.st_mode), open(p, "rb").read() if stat.S_ISREG(st.st_mode) else b"")
    return s

names = ["a", "b", "data.txt", ".hidden", "with space", "x" * 60, "é-ü", "skipme", "z1", "n-2"]
modes = {}                                      # path -> mode to set at the end
dirs_made = [top]
os.makedirs(top)

def fill(d, depth):
    used = set()
    for _ in range(rnd.randint(4, 12) if depth == 1 else rnd.randint(0, 7 if depth < 4 else 2)):
        n = rnd.choice(names) + ("" if rnd.random() < 0.5 else str(rnd.randint(0, 99)))
        if n in used:
            continue
        used.add(n)
        p = os.path.join(d, n)
        k = rnd.random()
        if k < (0.45 if depth < 3 else 0.25) and depth < 5:
            os.mkdir(p)
            dirs_made.append(p)
            fill(p, depth + 1)
            if PERMS and rnd.random() < 0.25:
                modes[p] = rnd.choice([0o000, 0o555])
        elif k < 0.55:
            with open(p, "wb") as f:
                f.write(os.urandom(rnd.randint(0, 3000)))
        elif k < 0.62:
            os.mkfifo(p)
        elif k < 0.70:
            os.link(os.path.join(out, rnd.choice(["of1", "of2"])), p)
        else:
            target = rnd.choice([os.path.join(out, "of1"), os.path.join(out, "odir"), out, "../" * depth + "outside",
                                 "nonexistent", ".", "..", rnd.choice(dirs_made)])
            os.symlink(target, p)
fill(top, 1)
if rnd.random() < 0.3:                          # a chain of empty directories
    p = top
    for i in range(rnd.randint(3, 12)):
        p = os.path.join(p, "c%d" % i)
        os.mkdir(p)
for p in sorted(modes, key=len, reverse=True):  # deepest first
    os.chmod(p, modes[p])
outside_before = snapshot(out)

# ------------------------------------------------------------- the model
DT = {stat.S_IFREG: 8, stat.S_IFDIR: 4, stat.S_IFLNK: 10, stat.S_IFIFO: 1}

def model(skip):
    """-> (before: {path: (depth, type)}, errs: {path: (depth, -errno)},
           entered: set of directories the walk goes into)"""
    before, errs, entered = {}, {}, set()
    def walk(p, depth):
        st = os.lstat(p)
        t = DT[stat.S_IFMT(st.st_mode)]
        before[p] = (depth, t)
        if t != 4 or (depth > 0 and os.path.basename(p) == skip):
            return
        entered.add(p)
        try:
            ns = os.listdir(p)
        except PermissionError:
            errs[p] = (depth, -13)
            return
        for n in ns:
            walk(os.path.join(p, n), depth + 1)
    walk(top, 0)
    return before, errs, entered

def check_walk(threads, flags, skip):
    what = "walk %s flags %d skip %s" % (threads, flags, skip)
    r = subprocess.run([BIN, "walk", top, threads, str(flags), skip], capture_output=True)
    if r.returncode != 0 or r.stderr:
        err("%s: exit %d %r" % (what, r.returncode, r.stderr[:200]))
        return
    lines = r.stdout.decode("utf-8", "surrogateescape").split("\n")
    if lines[-1] != "":
        err("%s: no final newline" % what)
    lines = lines[:-1]
    before, errs, entered = model(skip)
    if lines[-1] != "result 0 errors %d" % len(errs):
        err("%s: last line %r, want %d errors" % (what, lines[-1], len(errs)))
    calls = []
    for i, l in enumerate(lines[:-1]):
        head, name, same, parent, data = l.split("\t")
        kind, depth, typ, path = head.split(" ", 3)
        calls.append((kind, int(depth), int(typ), path, name, same, parent, data))
    seen_b, seen_e, seen_a = {}, {}, {}
    for i, (kind, depth, typ, path, name, same, parent, data) in enumerate(calls):
        d = {"B": seen_b, "E": seen_e, "A": seen_a}[kind]
        if path in d:
            err("%s: %s call twice for %s" % (what, kind, path))
        d[path] = i
        where = "%s: %s %s" % (what, kind, path)
        # name and dirfd
        if same != "same":
            err("%s: fstatat(dirfd, name) is not the path's inode" % where)
        sequential = threads == "s"
        if depth == 0 or (kind in "AE" and not sequential):
            if name != path:
                err("%s: name %r, want the whole path" % (where, name))
        elif name != os.path.basename(path):
            err("%s: name %r, want %r" % (where, name, os.path.basename(path)))
        # the parent's data, the directory's own data
        want_parent = "-" if depth == 0 else os.path.dirname(path)
        if parent != want_parent:
            err("%s: parent data %r, want %r" % (where, parent, want_parent))
        want_data = path if typ == 4 or kind in "AE" else "-"
        if data != want_data:
            err("%s: data %r, want %r" % (where, data, want_data))
        if kind == "A" and typ != 4:
            err("%s: type %d in an after call" % (where, typ))
    got_b = {p: (calls[i][1], calls[i][2]) for p, i in seen_b.items()}
    if got_b != before:
        diff = sorted(set(got_b.items()) ^ set(before.items()))[:6]
        err("%s: before calls differ from the model: %s" % (what, diff))
    got_e = {p: (calls[i][1], calls[i][2]) for p, i in seen_e.items()}
    if got_e != errs:
        err("%s: error calls %s, want %s" % (what, sorted(got_e.items())[:4], sorted(errs.items())[:4]))
    want_a = entered if flags & 1 else set()
    if set(seen_a) != want_a:
        err("%s: after calls for %s, want %s" % (what, sorted(set(seen_a) ^ want_a)[:6], "the directories entered"))
    # order: a directory's before call comes before everything in it; its
    # error and after calls after its before call; with WALK_POST nothing
    # below it after its after call; dir_walk: its subtree is one block
    for p, i in seen_b.items():
        if p != top and seen_b.get(os.path.dirname(p), 10**9) > i:
            err("%s: %s reported before its directory" % (what, p))
    for p, i in seen_e.items():
        if seen_b.get(p, 10**9) > i:
            err("%s: error call for %s before its before call" % (what, p))
    for p, a in seen_a.items():
        b = seen_b.get(p, 10**9)
        if b > a:
            err("%s: after call for %s before its before call" % (what, p))
            continue
        pre = p + "/"
        for j, c in enumerate(calls):
            inside = c[3].startswith(pre)
            if inside and not b < j < a:
                err("%s: %s %s comes outside %s's before/after calls" % (what, c[0], c[3], p))
                break
            if threads == "s" and b < j < a and not inside and not (c[3] == p and c[0] == "E"):
                err("%s: %s %s inside %s's block (dir_walk is depth first)" % (what, c[0], c[3], p))
                break

for threads in ("s", "1", "4", "0"):
    for flags in (0, 1):
        check_walk(threads, flags, "-")
check_walk("s", 1, "skipme")
check_walk("4", 1, "skipme")

# ---------------------------------------------------------- remove_tree
def all_below(p):
    """everything below p, opening the 000/555 directories for a moment"""
    mine = sorted(q for q in modes if q == p or q.startswith(p + "/"))
    for q in mine:
        os.chmod(q, 0o700)
    inside = [os.path.join(dp, n) for dp, dns, fns in os.walk(p) for n in dns + fns]
    for q in reversed(mine):
        os.chmod(q, modes[q])
    return inside

def rm_model():
    """-> (paths that stay, failures): rm -r with the rules of remove_tree.
    A file stays if its directory is not writable (1 failure); a directory
    that cannot be read stays with all in it unless it is empty (1); a
    directory stays if something in it stays (no new failure: ENOTEMPTY is
    not counted again) or if its parent is not writable (1)."""
    left, fails = set(), [0]
    def keep(p, parent_w):                     # -> it stays
        st = os.lstat(p)
        if not stat.S_ISDIR(st.st_mode):
            if not parent_w:
                left.add(p)
                fails[0] += 1
                return True
            return False
        mode = st.st_mode & 0o777
        if mode & 0o500 != 0o500:
            inside = all_below(p)
            if parent_w and not inside:
                return False
            left.add(p)
            left.update(inside)
            fails[0] += 1
            return True
        kept = [keep(os.path.join(p, n), bool(mode & 0o200)) for n in os.listdir(p)]
        if not parent_w:
            fails[0] += 1
        if any(kept) or not parent_w:
            left.add(p)
            return True
        return False
    keep(top, True)
    return left, fails[0]

def tree_now():
    s = set()
    if not os.path.lexists(top):
        return s
    for p in sorted(modes):
        if os.path.lexists(p):
            os.chmod(p, 0o700)
    for dp, dns, fns in os.walk(top):
        s.add(dp)
        for n in fns + dns:
            s.add(os.path.join(dp, n))
    return s

want_left, want_fails = rm_model()
r = subprocess.run([BIN, "rm", top], capture_output=True, text=True)
got = r.stdout.split()
want = ["0", "0"] if want_fails == 0 else ["-13", str(want_fails)]
if got != want:
    err("remove_tree: %r, want %r" % (r.stdout, " ".join(want)))
left = tree_now()
if left != want_left:
    err("remove_tree left %s, want %s" % (sorted(left ^ want_left)[:6], "the model's"))
if snapshot(out) != outside_before:
    err("remove_tree changed something outside the tree (through a link)")
if errors:
    print("\n".join(errors))
    sys.exit(1)
