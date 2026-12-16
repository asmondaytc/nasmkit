#!/usr/bin/env python3
"""A model of opts.inc's parser, checked against its two test programs.

    opts_model.py BINARY HELPFILE HELPFILE_LONG [CASES] [SEED] [--wrong]
    opts_model.py --commands BINARY HELPFILE [CASES] [SEED] [--wrong=KIND]

The first form checks tests/build/opts_test (every kind of option), the
second tests/build/optsx_test (commands with their own tables, optional
values, negative numbers; HELPFILE holds the help of every table in both
kinds of mode, each after a line "@@ TABLE MODE").

Builds CASES random argument vectors (default 4000) from a pool of options,
values and operands, in random modes (OPTS_PERMUTE, OPTS_IN_ORDER,
OPTS_OPERANDS_FIRST, each with or without OPTS_LONG_ONLY) and, for
opts_test, with random operand limits; runs the program on each and
compares stdout, stderr and the exit status with what the model says.
Prints one summary line; exit status 1 if anything differs.

"--wrong" makes the model deliberately wrong, to show the check catches it:
--wrong or --wrong=prefix   shortened long names are not accepted
--wrong=optional            an optional value is taken from the next argument
--wrong=signed              a signed number may not start with +
"""
import random
import re
import subprocess
import sys

U64 = 2**64 - 1
IMIN, IMAX = -2**63, 2**63 - 1
NEEDS = {"number", "size", "string", "list", "choice", "call"}
WRONG = ""


class Entry:
    """kind, short, long, variable, extra (flag: value; number: (min, max);
    list: max; choice: words), optional (the value without one: a string,
    or "NULL" for a function called with 0), signed"""

    def __init__(self, kind, short, long, var, extra=None, optional=None, signed=False):
        self.kind, self.short, self.long, self.var = kind, short, long, var
        self.extra, self.optional, self.signed = extra, optional, signed


class Table:
    def __init__(self, key, entries, commands=(), mn=0, mx=-1, version=None):
        self.key, self.entries, self.commands = key, list(entries), list(commands)
        self.mn, self.mx, self.version = mn, mx, version
        self.mode = 0
        # the automatic -h/--help and --version (no table here takes them)
        self.entries.append(Entry("help", "h", "help", None))
        if version:
            self.entries.append(Entry("version", None, "version", None))


class Stop(Exception):
    def __init__(self, out, err, rc):
        self.out, self.err, self.rc = out, err, rc


def parse_number(t):
    if not t or not all(c in "0123456789" for c in t):
        return None
    v = int(t)
    return v if v <= U64 else None


def parse_signed(t):
    sign = 1
    if t[:1] == "-":
        sign, t = -1, t[1:]
    elif t[:1] == "+" and WRONG != "signed":
        t = t[1:]
    v = parse_number(t)
    if v is None:
        return None
    v *= sign
    return v if IMIN <= v <= IMAX else None


def parse_size(t):
    m = re.fullmatch(r"([0-9]+)([ckKmMgGtT]?)", t)
    if not m:
        return None
    v = int(m.group(1))
    if v > U64:
        return None
    sh = {"": 0, "c": 0, "k": 10, "m": 20, "g": 30, "t": 40}[m.group(2).lower()]
    if v > (U64 >> sh):
        return None
    return v << sh


def hexval(value):
    if not re.fullmatch(r"(0[xX])?[0-9a-fA-F]+", value):
        return None
    h = int(value, 16) & U64
    return h - 2**64 if h >> 63 else h


def run_model(prog, top, args, helps, st, call_fn, after):
    """The parser: prog is the program name, top the first table, st the
    variables (changed), call_fn(entry, value) -> reason or None for
    opt_call, after(table, ops) for checks after the parse (opts_fail).
    Returns (stdout, stderr, status)."""
    path = []
    cur = [top]

    def fail(msg):
        t = cur[0]
        hint = f"   ({prog}" + "".join(" " + p for p in path) + " -h: help)"
        raise Stop("", f"{prog}: {msg}\nusage: {USAGES[t.key]}{hint}\n", 2)

    def longonly():
        return bool(cur[0].mode & 4)

    def find_short(c):
        for e in cur[0].entries:
            if e.short == c:
                return e
        return None

    def find_long(name):
        if not name:
            return None
        pre = []
        for e in cur[0].entries:
            if e.long is None:
                continue
            if e.long == name:
                return e
            if e.long.startswith(name):
                pre.append(e)
        if WRONG == "prefix":
            return None
        if len(pre) == 1:
            return pre[0]
        if len(pre) > 1:
            return "ambiguous"
        return None

    def rng(lo, hi, signed):
        if not signed:
            return f"{lo} to {hi}" if hi != U64 else f"at least {lo}"
        if hi == IMAX:
            return f"at least {lo}"
        if lo == IMIN:
            return f"at most {hi}"
        return f"{lo} to {hi}"

    def apply(e, value, nm):
        kind, var, extra = e.kind, e.var, e.extra
        if kind == "flag":
            st[var] = extra
        elif kind == "count":
            st[var] += 1
        elif kind == "number":
            v = parse_signed(value) if e.signed else parse_number(value)
            if v is None:
                fail(f"option {nm}: '{value}' is not a number")
            if not extra[0] <= v <= extra[1]:
                fail(f"option {nm}: '{value}' is out of range ({rng(extra[0], extra[1], e.signed)})")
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
        elif kind in ("call", "call0"):
            reason = call_fn(e, value)
            if reason:
                fail(f"option {nm}: {reason}")
        elif kind == "help":
            raise Stop(helps[(cur[0].key, longonly())], "", 0)
        elif kind == "version":
            raise Stop(cur[0].version + "\n", "", 0)

    pos = [0]

    def next_arg():
        if pos[0] < len(args):
            pos[0] += 1
            return args[pos[0] - 1]
        return None

    def take(e, value, has, nm):
        if e.kind in NEEDS:
            if not has and e.optional is not None:
                if WRONG == "optional" and pos[0] < len(args):
                    value = next_arg()
                else:
                    value = None if e.optional == "NULL" else e.optional
            elif not has:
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
            dash = "-" if longonly() else "--"
            cands = " ".join(dash + x.long for x in cur[0].entries
                             if x.long is not None and x.long.startswith(name))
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
            if e.kind in NEEDS:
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
    try:
        seen = stopped = False
        while True:
            a = next_arg()
            if a is None:
                break
            t = cur[0]
            order = t.mode & 3
            if stopped or not a.startswith("-") or a == "-":
                if t.commands:
                    found = [c for c in t.commands if c[0] == a]
                    if not found:
                        fail(f"unknown command '{a}'")
                    st["command:" + t.key] = t.commands.index(found[0])
                    path.append(a)
                    cur[0] = found[0][1]
                    seen = stopped = False
                    continue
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
            elif longonly():
                do_single(a)
            else:
                do_short(a[1:])
        t = cur[0]
        if t.commands:
            fail("missing command")
        if len(ops) < t.mn:
            fail("missing operand")
        if t.mx != -1 and len(ops) > t.mx:
            fail(f"extra operand '{ops[t.mx]}'")
        after(t, ops, fail)
    except Stop as s:
        return s.out, s.err, s.rc
    return cur[0], ops


USAGES = {}

# ---------------------------------------------------------------- opts_test

CHOICES = ["oldest", "newest", "shortest", "first"]
OPTT = Table("optt", [
    Entry("flag", "a", "all", "all", 1),
    Entry("flag", None, "none", "all", 7),
    Entry("flag", "b", None, "b", 1),
    Entry("count", "v", "verbose", "verbose"),
    Entry("flag", None, "verbatim", "verbatim", 1),
    Entry("number", "j", "jobs", "jobs", (1, 64)),
    Entry("number", "n", "number", "number", (0, U64)),
    Entry("size", "s", "size", "size"),
    Entry("string", "o", "output", "output"),
    Entry("list", "g", "glob", "globs", 3),
    Entry("choice", "k", "keep", "keep", CHOICES),
    Entry("call", "x", "hex", "hex"),
    Entry("call0", "z", None, "z"),
    Entry("flag", None, "a-very-long-option-name", "long", 1),
], version="optt 1.0")
USAGES["optt"] = "optt [options] FILE..."


def optt_case(args, mode, mn, mx, helps):
    OPTT.mode, OPTT.mn, OPTT.mx = mode, mn, mx
    st = dict(all=0, b=0, verbose=0, verbatim=0, jobs=0, number=0, size=0,
              output="-", keep=-1, hex=-1, z=0, long=0, globs=[])

    def call(e, value):
        if e.kind == "call0":
            st["z"] += 1
            return None
        h = hexval(value)
        if h is None:
            return "not a hex number"
        st["hex"] = h
        return None

    def after(t, ops, fail):
        if len(ops) == 1 and ops[0] == "fail":
            fail("something is wrong with 'fail' (42)")

    r = run_model("optt", OPTT, args, helps, st, call, after)
    if len(r) == 3:
        return r
    ops = r[1]
    out = (f"all={st['all']} b={st['b']} verbose={st['verbose']} verbatim={st['verbatim']} "
           f"jobs={st['jobs']} number={st['number']} size={st['size']}\n"
           f"output={st['output']} keep={st['keep']} hex={st['hex']} z={st['z']} "
           f"long={st['long']} globs={len(st['globs'])}:"
           + "".join(f" [{g}]" for g in st["globs"])
           + f"\noperands={len(ops)}:" + "".join(f" [{o}]" for o in ops) + "\n")
    return out, "", 0


NUMS = ["0", "1", "4", "64", "65", "18446744073709551615", "18446744073709551616", "x", "", "4k", "-1"]
SIZES = ["10", "10c", "4k", "4K", "2M", "2m", "1G", "1g", "1T", "1t", "16777215T", "16777216T",
         "16777216t", "4q", "", "k", "m", "18446744073709551615"]
HEXES = ["ff", "1A", "zz", "", "0x10", "10g", "0x"]
WORDS = CHOICES + ["bad", "old", ""]
PLAIN = ["-a", "-b", "-v", "-vv", "-ab", "-avb", "-bz", "-z", "-zz", "--all", "--al",
         "--none", "--no", "--verbose", "--verbo", "--verb", "--verba", "--ver", "--b",
         "--all=1", "-q", "-aq", "--nope", "--nope=3", "--", "--", "-", "-a-b", "--=x",
         "--a-very-long-option-name", "--a", "--a-v", "-all", "-none", "-verbose",
         "-verbo", "-ver", "-qq", "-bogus", "-size", "-keep", "-glob", "-o", "-g",
         "-j", "-n", "-s", "-k", "-x", "--jobs", "--number", "--size", "--output",
         "--glob", "--keep", "--hex", "-help", "-version"]


def optt_token(r):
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


def optt_vector(r):
    args = [optt_token(r) for _ in range(r.randrange(0, 7))]
    mode = r.choice([0, 0, 1, 2, 4, 5, 6])
    mn, mx = (0, -1)
    if r.random() < 0.2:
        mn = r.randrange(0, 3)
        mx = r.choice([-1, mn, mn + 1])
    env = {"OPTT_MODE": str(mode), "OPTT_MIN": str(mn), "OPTT_MAX": str(mx)}
    return args, env, lambda helps: optt_case(args, mode, mn, mx, helps)

# --------------------------------------------------------------- optsx_test

MA = Table("remote-add", [Entry("flag", "f", "fetch", "fetch", 1)], mn=2, mx=2)
MR = Table("remote-remove", [], mn=1, mx=1)
M = Table("remote", [Entry("flag", "n", "dry-run", "dry", 1)],
          commands=[("add", MA), ("remove", MR), ("rm", MR)])
R = Table("run", [
    Entry("flag", "x", "trace", "trace", 1),
    Entry("count", "v", "verbose", "verbose"),
    Entry("number", "n", "nice", "nice", (IMIN, IMAX), signed=True),
    Entry("number", "p", "prio", "prio", (-20, IMAX), signed=True),
    Entry("number", "q", "quota", "quota", (IMIN, 10), signed=True),
    Entry("number", "j", "jobs", "jobs", (1, 64), optional="4"),
    Entry("string", "l", "log", "log", optional="run.log"),
    Entry("size", "m", "mem", "mem", optional="1m"),
    Entry("call", "d", "debug", "debug", optional="NULL"),
    Entry("string", "e", "env", "env"),
], mn=1, mx=-1)
L = Table("list", [
    Entry("flag", "1", "one", "one", 1),
    Entry("flag", "a", "all", "all", 1),
    Entry("list", "g", "glob", "globs", 3, optional="*"),
    Entry("choice", "s", "sort", "sort", ["name", "size", "time"], optional="name"),
    Entry("number", "o", "offset", "offset", (-100, 100), signed=True),
])
T = Table("top", [
    Entry("count", "v", "verbose", "verbose"),
    Entry("choice", "c", "color", "color", ["never", "always", "auto"], optional="always"),
    Entry("number", "o", "offset", "offset", (-100, 100), signed=True),
], commands=[("run", R), ("list", L), ("remote", M)], version="optx 2.0")
USAGES.update({"top": "optx [options] COMMAND [ARGS...]", "run": "optx run [options] PROG [ARG...]",
               "list": "optx list [options] [PATTERN...]",
               "remote": "optx remote [options] COMMAND [ARGS...]",
               "remote-add": "optx remote add [options] NAME URL",
               "remote-remove": "optx remote remove NAME"})


def optx_case(args, mode, submode, helps):
    T.mode = mode
    for t in (R, L, M, MA, MR):
        t.mode = submode
    st = {"verbose": 0, "color": -1, "offset": 0, "trace": 0, "nice": 0, "prio": 0,
          "quota": 0, "jobs": 0, "log": "-", "mem": 0, "debug": -1, "env": "-", "one": 0,
          "all": 0, "sort": -1, "dry": 0, "fetch": 0, "globs": [],
          "command:top": -1, "command:remote": -1}

    def call(e, value):
        if value is None:
            st["debug"] = 1
            return None
        h = hexval(value)
        if h is None:
            return "not a hex number"
        st["debug"] = h
        return None

    def after(t, ops, fail):
        if t is R and ops and ops[0] == "fail":
            fail(f"something is wrong with '{ops[0]}'")

    r = run_model("optx", T, args, helps, st, call, after)
    if len(r) == 3:
        return r
    t, ops = r
    s = st
    out = (f"verbose={s['verbose']} color={s['color']} offset={s['offset']} trace={s['trace']} "
           f"nice={s['nice']} prio={s['prio']} quota={s['quota']} jobs={s['jobs']}\n"
           f"log={s['log']} mem={s['mem']} debug={s['debug']} env={s['env']} one={s['one']} "
           f"all={s['all']} sort={s['sort']} dry={s['dry']} fetch={s['fetch']} "
           f"globs={len(s['globs'])}:" + "".join(f" [{g}]" for g in s["globs"])
           + f"\ntable={t.key} command={s['command:top']}/{s['command:remote']} "
           f"operands={len(ops)}:" + "".join(f" [{o}]" for o in ops) + "\n")
    return out, "", 0


SNUMS = ["0", "5", "-5", "+7", "-0", "100", "-100", "101", "-101", "5-", "-", "+", "--5", "",
         "x", "-x", "9223372036854775807", "9223372036854775808", "-9223372036854775808",
         "-9223372036854775809", "18446744073709551616", "-20", "-21", "10", "11"]
GOOD = {"c": ["never", "always", "auto"], "j": ["1", "4", "64"], "l": ["out.log"], "m": ["1m", "2G", "3t"],
        "d": ["ff", "0x1f"], "g": ["*.c"], "s": ["name", "size", "time"], "e": ["HOME"],
        "o": ["0", "-5", "+7", "100", "-100"], "n": ["-9223372036854775808", "9223372036854775807", "-3"],
        "p": ["-20", "5"], "q": ["-5", "10"]}
OPTVALS = {"c": ["never", "always", "auto", "", "al", "x"], "j": ["0", "1", "4", "64", "65", "-1", "x", ""],
           "l": ["out.log", "", "-x"], "m": ["1m", "2G", "3t", "4q", "", "-1"],
           "d": ["ff", "zz", "", "0x1f"], "g": ["*.c", "", "-a"], "s": ["name", "size", "time", "x", ""],
           "e": ["HOME", "", "-v"]}
LONGN = {"v": "verbose", "c": "color", "o": "offset", "x": "trace", "n": "nice", "p": "prio",
         "q": "quota", "j": "jobs", "l": "log", "m": "mem", "d": "debug", "e": "env", "1": "one",
         "a": "all", "g": "glob", "s": "sort", "f": "fetch"}
POOLS = {  # option letters of each table, and other tokens for it
    "top": ("vco", ["-h", "--help", "--version", "--vers", "--col", "--off=3", "-vv", "-cv", "-vc",
                    "-x", "-5", "-1", "--nope", "--", "-vco-5"]),
    "run": ("xvnpqjlmde", ["-h", "--help", "--version", "-xv", "-vx", "-jx", "-xj", "-5", "-1", "--j",
                           "--de", "--n=-3", "-ld", "-dl", "prog", "fail", "a", "-", "--"]),
    "list": ("1agso", ["-h", "-15", "-51", "-1a", "-a1", "-5", "-g", "-gs", "-sg", "--so", "--o",
                       "--sort", "pat", "-", "--", "-o"]),
    "remote": ("n", ["-h", "-n", "--dry", "--dry-run=1", "-x", "add", "remove", "rm", "re", "ad"]),
    "remote-add": ("f", ["-h", "-f", "--fetch", "name", "url", "x", "-"]),
    "remote-remove": ("", ["-h", "--help", "name", "x", "-v"]),
}
COMMANDS = {"top": ["run", "list", "remote", "frob", "ru", "-", "RUN"],
            "remote": ["add", "remove", "rm", "frob", "-"]}


def optx_option(r, letters, lo):
    c = r.choice(letters)
    one = "-" if lo else "--"           # (one dash: mostly in long-only mode)
    if r.random() < 0.1:
        one = "-"
    if c in GOOD and r.random() < 0.85:
        v = r.choice(GOOD[c])
    elif c in "nopq":
        v = r.choice(SNUMS)
    elif c in OPTVALS:
        v = r.choice(OPTVALS[c])
    else:
        v = None
    form = r.randrange(5)
    if v is None:
        return [r.choice(["-" + c, "--" + LONGN[c], one + LONGN[c]])]
    if form == 0:
        return ["-" + c + v]
    if form == 1:
        return ["--" + LONGN[c] + "=" + v]
    if form == 2:
        return ["-" + c, v]          # the value as the next argument
    if form == 3:
        return [r.choice(["-" + c, "--" + LONGN[c]])]    # no value
    return [one + LONGN[c] + "=" + v]


def optx_tokens(r, key, lo):
    letters, other = POOLS[key]
    out = []
    for _ in range(r.randrange(0, 4)):
        if letters and r.random() < 0.8:
            out += optx_option(r, letters, lo)
        elif r.random() < 0.35:
            out.append(r.choice(other))
    # the operands (for a table with commands: none, the command follows)
    if key in ("run", "list", "remote-add", "remote-remove") and r.random() < 0.8:
        n = {"run": r.randrange(1, 3), "list": r.randrange(0, 3), "remote-add": 2, "remote-remove": 1}[key]
        out += [r.choice(["prog", "x", "a b", "fail"]) for _ in range(n)]
    return out


def optx_vector(r):
    mode = r.choice([0, 0, 1, 2, 4, 5, 6])
    submode = r.choice([0, 0, 1, 2, 4, 5, 6])
    args = optx_tokens(r, "top", mode & 4)
    if r.random() < 0.92:
        cmd = r.choice(COMMANDS["top"][:3] * 4 + COMMANDS["top"])
        args.append(cmd)
        key = {"run": "run", "list": "list", "remote": "remote"}.get(cmd)
        if key:
            args += optx_tokens(r, key, submode & 4)
            if key == "remote" and r.random() < 0.85:
                sub = r.choice(COMMANDS["remote"][:3] * 3 + COMMANDS["remote"])
                args.append(sub)
                k2 = {"add": "remote-add", "remove": "remote-remove", "rm": "remote-remove"}.get(sub)
                if k2:
                    args += optx_tokens(r, k2, submode & 4)
            if r.random() < 0.1:      # options of another table after it
                args += optx_tokens(r, r.choice(list(POOLS)), submode & 4)
    env = {"OPTX_MODE": str(mode), "OPTX_SUBMODE": str(submode)}
    return args, env, lambda helps: optx_case(args, mode, submode, helps)


def read_helps(path):
    helps = {}
    key = None
    for line in open(path).read().splitlines(keepends=True):
        if line.startswith("@@ "):
            name, mode = line.split()[1:3]
            key = (name, mode == "4")
            helps[key] = ""
        else:
            helps[key] += line
    return helps


def main():
    global WRONG
    wrong = [a for a in sys.argv[1:] if a.startswith("--wrong")]
    argv = [a for a in sys.argv[1:] if not a.startswith("--wrong")]
    if wrong:
        WRONG = wrong[0].partition("=")[2] or "prefix"
    if argv[0] == "--commands":
        binary, helps = argv[1], read_helps(argv[2])
        rest = argv[3:]
        vector = optx_vector
    else:
        binary, hf, hfl = argv[0], argv[1], argv[2]
        helps = {("optt", False): open(hf).read(), ("optt", True): open(hfl).read()}
        rest = argv[3:]
        vector = optt_vector
    cases = int(rest[0]) if len(rest) > 0 else 4000
    seed = int(rest[1]) if len(rest) > 1 else 1
    r = random.Random(seed)
    nbad = 0
    first = ""
    kinds = {"ok": 0, "error": 0, "help/version": 0}
    for _ in range(cases):
        args, env, model = vector(r)
        p = subprocess.run([binary] + args, capture_output=True, env=env)
        got = (p.stdout.decode(), p.stderr.decode(), p.returncode)
        want = model(helps)
        if want[2] == 2:
            kinds["error"] += 1
        elif want[1] == "" and want[0].startswith(("usage", "optt 1.0", "optx 2.0")):
            kinds["help/version"] += 1
        else:
            kinds["ok"] += 1
        if got != want:
            nbad += 1
            if not first:
                first = f"env={env} args={args!r}\n got={got!r}\nwant={want!r}"
    print(f"{cases} argument vectors ({kinds['ok']} parsed, {kinds['error']} mistakes, "
          f"{kinds['help/version']} help/version): {nbad} differ")
    if first:
        print(first)
    sys.exit(1 if nbad else 0)


if __name__ == "__main__":
    main()
