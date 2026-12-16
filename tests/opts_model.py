#!/usr/bin/env python3
"""A model of opts.inc's parser, checked against tests/build/opts_test.

    opts_model.py BINARY HELPFILE HELPFILE_LONG [CASES] [SEED]

Builds CASES random argument vectors (default 4000) from a pool of options,
values and operands, in random modes (OPTS_PERMUTE, OPTS_IN_ORDER,
OPTS_OPERANDS_FIRST, each with or without OPTS_LONG_ONLY) and with random
operand limits; runs the program on each and compares stdout, stderr and
the exit status with what the model says. Prints one summary line; exit
status 1 if anything differs. "--wrong" makes the model deliberately wrong
(the shortened long names are not accepted), to show the check catches it.
"""
import random
import re
import subprocess
import sys

U64 = 2**64 - 1
CHOICES = ["oldest", "newest", "shortest", "first"]
# kind, short, long, variable, extra  (the table in opts_test.asm, in order)
ENTRIES = [
    ("flag", "a", "all", "all", 1),
    ("flag", None, "none", "all", 7),
    ("flag", "b", None, "b", 1),
    ("count", "v", "verbose", "verbose", None),
    ("flag", None, "verbatim", "verbatim", 1),
    ("number", "j", "jobs", "jobs", (1, 64)),
    ("number", "n", "number", "number", (0, U64)),
    ("size", "s", "size", "size", None),
    ("string", "o", "output", "output", None),
    ("list", "g", "glob", "globs", 3),
    ("choice", "k", "keep", "keep", CHOICES),
    ("call", "x", "hex", "hex", None),
    ("call0", "z", None, "z", None),
    ("flag", None, "a-very-long-option-name", "long", 1),
    ("help", "h", "help", None, None),
    ("version", None, "version", None, None),
]
NEEDS = {"number", "size", "string", "list", "choice", "call"}
USAGE = "usage: optt [options] FILE...   (optt -h: help)\n"
WRONG = False


class Stop(Exception):
    def __init__(self, out, err, rc):
        self.out, self.err, self.rc = out, err, rc


def fail(msg):
    raise Stop("", "optt: " + msg + "\n" + USAGE, 2)


def parse_number(t):
    if not t or not all(c in "0123456789" for c in t):
        return None
    v = int(t)
    return v if v <= U64 else None


def parse_size(t):
    m = re.fullmatch(r"([0-9]+)([ckKMGT]?)", t)
    if not m:
        return None
    v = int(m.group(1))
    if v > U64:
        return None
    sh = {"": 0, "c": 0, "k": 10, "K": 10, "M": 20, "G": 30, "T": 40}[m.group(2)]
    if v > (U64 >> sh):
        return None
    return v << sh


def run_model(args, mode, mn, mx, helps):
    longonly = bool(mode & 4)
    order = mode & 3
    dash = "-" if longonly else "--"
    st = dict(all=0, b=0, verbose=0, verbatim=0, jobs=0, number=0, size=0,
              output="-", keep=-1, hex=-1, z=0, long=0, globs=[])

    def find_short(c):
        for e in ENTRIES:
            if e[1] == c:
                return e
        return None

    def find_long(name):
        if not name:
            return None
        pre = []
        for e in ENTRIES:
            if e[2] is None:
                continue
            if e[2] == name:
                return e
            if e[2].startswith(name):
                pre.append(e)
        if WRONG:
            return None
        if len(pre) == 1:
            return pre[0]
        if len(pre) > 1:
            return "ambiguous"
        return None

    def apply(e, value, nm):
        kind, var, extra = e[0], e[3], e[4]
        if kind == "flag":
            st[var] = extra
        elif kind == "count":
            st[var] += 1
        elif kind == "number":
            v = parse_number(value)
            if v is None:
                fail(f"option {nm}: '{value}' is not a number")
            if not extra[0] <= v <= extra[1]:
                fail(f"option {nm}: '{value}' is out of range ({extra[0]} to {extra[1]})")
            st[var] = v
        elif kind == "size":
            v = parse_size(value)
            if v is None:
                fail(f"option {nm}: '{value}' is not a size (like 4096, 10k, 2M, 1G)")
            st[var] = v
        elif kind == "string":
            st[var] = value
        elif kind == "list":
            if len(st[var]) >= extra:
                fail(f"option {nm} given more than {extra} times")
            st[var].append(value)
        elif kind == "choice":
            if value not in extra:
                fail(f"option {nm}: '{value}' is not one of: " + ", ".join(extra))
            st[var] = extra.index(value)
        elif kind == "call":
            if not re.fullmatch(r"(0[xX])?[0-9a-fA-F]+", value):
                fail(f"option {nm}: not a hex number")
            h = int(value, 16) & U64
            st["hex"] = h - 2**64 if h >> 63 else h
        elif kind == "call0":
            st["z"] += 1
        elif kind == "help":
            raise Stop(helps[longonly], "", 0)
        elif kind == "version":
            raise Stop("optt 1.0\n", "", 0)

    it = iter(range(len(args)))
    pos = [0]

    def next_arg():
        if pos[0] < len(args):
            pos[0] += 1
            return args[pos[0] - 1]
        return None

    def take(e, value, has, nm):
        if e[0] in NEEDS:
            if not has:
                value = next_arg()
                if value is None:
                    fail(f"option {nm} needs a value")
        else:
            if has:
                fail(f"option {nm} takes no value")
            value = None
        apply(e, value, nm)

    def do_long(text, ndash):
        body = text[ndash:]
        name, eq, value = body.partition("=")
        nm = text[:ndash] + name
        e = find_long(name)
        if e is None:
            fail(f"unknown option {nm}")
        if e == "ambiguous":
            cands = " ".join(dash + x[2] for x in ENTRIES
                             if x[2] is not None and x[2].startswith(name))
            fail(f"option {nm} is ambiguous: {cands}")
        take(e, value, bool(eq), nm)

    def do_short(letters):
        i = 0
        while i < len(letters):
            c = letters[i]
            nm = "-" + c
            e = find_short(c)
            if e is None:
                fail(f"unknown option {nm}")
            if e[0] in NEEDS:
                rest = letters[i + 1:]
                take(e, rest, bool(rest), nm)
                return
            take(e, None, False, nm)
            i += 1

    def do_single(text):
        body = text[1:]
        if len(body) == 1 and find_short(body):
            return do_short(body)
        name = body.partition("=")[0]
        if find_long(name) is not None:
            return do_long(text, 1)
        if find_short(body[0]):
            return do_short(body)
        fail(f"unknown option -{name}")

    ops = []
    seen = stopped = False
    try:
        while True:
            a = next_arg()
            if a is None:
                break
            if stopped or not a.startswith("-") or a == "-":
                if order == 2 and seen and not stopped:
                    fail(f"'{a}' must come before the options")
                ops.append(a)
                if order == 1:
                    stopped = True
                continue
            if a == "--":
                stopped = True
                continue
            seen = True
            if a.startswith("--"):
                do_long(a, 2)
            elif longonly:
                do_single(a)
            else:
                do_short(a[1:])
        if len(ops) < mn:
            fail("missing operand")
        if mx != -1 and len(ops) > mx:
            fail(f"extra operand '{ops[mx]}'")
        if len(ops) == 1 and ops[0] == "fail":
            fail("something is wrong with 'fail' (42)")
    except Stop as s:
        return s.out, s.err, s.rc
    out = (f"all={st['all']} b={st['b']} verbose={st['verbose']} verbatim={st['verbatim']} "
           f"jobs={st['jobs']} number={st['number']} size={st['size']}\n"
           f"output={st['output']} keep={st['keep']} hex={st['hex']} z={st['z']} "
           f"long={st['long']} globs={len(st['globs'])}:"
           + "".join(f" [{g}]" for g in st["globs"])
           + f"\noperands={len(ops)}:" + "".join(f" [{o}]" for o in ops) + "\n")
    return out, "", 0


NUMS = ["0", "1", "4", "64", "65", "18446744073709551615", "18446744073709551616", "x", "", "4k", "-1"]
SIZES = ["10", "10c", "4k", "4K", "2M", "1G", "1T", "16777215T", "16777216T", "4q", "", "k", "18446744073709551615"]
HEXES = ["ff", "1A", "zz", "", "0x10", "10g", "0x"]
WORDS = CHOICES + ["bad", "old", ""]
PLAIN = ["-a", "-b", "-v", "-vv", "-ab", "-avb", "-bz", "-z", "-zz", "--all", "--al",
         "--none", "--no", "--verbose", "--verbo", "--verb", "--verba", "--ver", "--b",
         "--all=1", "-q", "-aq", "--nope", "--nope=3", "--", "--", "-", "-a-b", "--=x",
         "--a-very-long-option-name", "--a", "--a-v", "-all", "-none", "-verbose",
         "-verbo", "-ver", "-qq", "-bogus", "-size", "-keep", "-glob", "-o", "-g",
         "-j", "-n", "-s", "-k", "-x", "--jobs", "--number", "--size", "--output",
         "--glob", "--keep", "--hex", "-help", "-version"]


def token(r):
    p = r.random()
    if p < 0.30:
        return r.choice(["x", "y", "file", "dir/a", "fail", "-", "a b"])
    if p < 0.62:
        return r.choice(PLAIN)
    if p < 0.66:
        return r.choice(["-h", "--help", "--version", "--he", "--vers"])
    kind = r.choice(["j", "n", "s", "o", "g", "k", "x", "zj", "bk"])
    val = {"j": NUMS, "n": NUMS, "s": SIZES, "o": ["out", "", "-a"], "g": ["*.c", "a", ""],
           "k": WORDS, "x": HEXES, "zj": NUMS, "bk": WORDS}[kind]
    v = r.choice(val)
    longn = {"j": "jobs", "n": "number", "s": "size", "o": "output", "g": "glob",
             "k": "keep", "x": "hex", "zj": None, "bk": None}[kind]
    form = r.randrange(3)
    if form == 0 or longn is None:
        return "-" + kind + v
    if form == 1:
        return "--" + longn + "=" + v
    return "-" + longn + "=" + v


def main():
    global WRONG
    argv = [a for a in sys.argv[1:] if a != "--wrong"]
    WRONG = "--wrong" in sys.argv
    binary, hf, hfl = argv[0], argv[1], argv[2]
    cases = int(argv[3]) if len(argv) > 3 else 4000
    seed = int(argv[4]) if len(argv) > 4 else 1
    helps = {False: open(hf).read(), True: open(hfl).read()}
    r = random.Random(seed)
    nbad = 0
    first = ""
    kinds = {"ok": 0, "error": 0, "help/version": 0}
    for _ in range(cases):
        args = [token(r) for _ in range(r.randrange(0, 7))]
        mode = r.choice([0, 0, 1, 2, 4, 5, 6])
        mn, mx = (0, -1)
        if r.random() < 0.2:
            mn = r.randrange(0, 3)
            mx = r.choice([-1, mn, mn + 1])
        env = {"OPTT_MODE": str(mode), "OPTT_MIN": str(mn), "OPTT_MAX": str(mx)}
        p = subprocess.run([binary] + args, capture_output=True, env=env)
        got = (p.stdout.decode(), p.stderr.decode(), p.returncode)
        want = run_model(args, mode, mn, mx, helps)
        if want[2] == 2:
            kinds["error"] += 1
        elif want[1] == "" and want[0].startswith(("usage", "optt 1.0")):
            kinds["help/version"] += 1
        else:
            kinds["ok"] += 1
        if got != want:
            nbad += 1
            if not first:
                first = f"mode={mode} min={mn} max={mx} args={args!r}\n got={got!r}\nwant={want!r}"
    print(f"{cases} argument vectors ({kinds['ok']} parsed, {kinds['error']} mistakes, "
          f"{kinds['help/version']} help/version): {nbad} differ")
    if first:
        print(first)
    sys.exit(1 if nbad else 0)


if __name__ == "__main__":
    main()
