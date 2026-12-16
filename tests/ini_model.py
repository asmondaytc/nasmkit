#!/usr/bin/env python3
"""ini_model.py PROGRAM TMPDIR SEED COUNT - checks ini.inc against a Python
model of its syntax (run by tests/checks/ini.sh).

Writes COUNT random INI files (tricky whitespace, comments, quotes, CRLF,
a byte order mark, no final newline, empty values, duplicate keys and
sections, and in some files one bad line), runs `ini_test load` and
`ini_test parse` on each with random lookups, and compares the output
with what the model gives. Prints a summary; exit status 1 on a difference.
"""
import os, random, subprocess, sys

WS = b" \t\r"
M64 = 2**64


def parse(data):
    """-> ('ok', {(sec, key): val} in file order) or ('error', line)"""
    if data.startswith(b"\xef\xbb\xbf"):
        data = data[3:]
    lines = data.split(b"\n")
    if lines[-1] == b"":
        lines.pop()
    ents, cur = {}, None
    for n, line in enumerate(lines, 1):
        if b"\0" in line:
            return ("error", n)
        t = line.strip(WS)
        if not t or t[:1] in (b";", b"#"):
            continue
        if t[:1] == b"[":
            q = t.find(b"]", 1)
            if q < 0:
                return ("error", n)
            r = t[q + 1:].lstrip(b" \t")
            if r and r[:1] not in (b";", b"#"):
                return ("error", n)
            name = t[1:q].strip(WS)
            if not name:
                return ("error", n)
            cur = name
            continue
        eq = t.find(b"=")
        if eq < 0:
            return ("error", n)
        key = t[:eq].strip(WS)
        if not key:
            return ("error", n)
        v = t[eq + 1:].strip(WS)
        if v[:1] == b'"':
            q = v.find(b'"', 1)
            if q < 0:
                return ("error", n)
            r = v[q + 1:].lstrip(b" \t")
            if r and r[:1] not in (b";", b"#"):
                return ("error", n)
            v = v[1:q]
        else:
            for i, c in enumerate(v):
                if c in b";#" and (i == 0 or v[i - 1] in b" \t"):
                    v = v[:i].rstrip(WS)
                    break
        if cur is None:
            cur = b""
        ents[(cur, key)] = (v, n)          # the later line wins
    return ("ok", ents)


def num(v):
    s, neg = v, False
    if s[:1] in (b"+", b"-"):
        neg, s = s[:1] == b"-", s[1:]
    if s[:2].lower() == b"0x":
        h = s[2:]
        if not h or len(h) > 16 or any(c not in b"0123456789abcdefABCDEF" for c in h):
            return None
        m = int(h, 16)
    else:
        if not s or any(c not in b"0123456789" for c in s):
            return None
        m = int(s)
        if m >= 2**63 + neg:
            return None
    m = (-m if neg else m) % M64
    return m - M64 if m >= 2**63 else m


def boolean(v):
    v = v.lower()
    if v in (b"yes", b"true", b"on", b"1"):
        return 1
    if v in (b"no", b"false", b"off", b"0"):
        return 0
    return None


SECS = [b"main", b"Main", b"server", b"a b", b"x.y", b"db-1", b"s", b"[odd", b"=eq"]
KEYS = [b"host", b"Host", b"port", b"name", b"my key", b"k", b"path", b"a.b", b"k]", b"x;y", b"x#y"]
NUMS = [b"0", b"42", b"-0", b"+7", b"-15", b"0x1F", b"0XfF", b"-0x10", b"0x", b"12a",
        b"9223372036854775807", b"9223372036854775808", b"-9223372036854775808",
        b"-9223372036854775809", b"0xFFFFFFFFFFFFFFFF", b"0x10000000000000000",
        b"18446744073709551616", b"1 2", b"--1", b"+", b"007"]
BOOLS = [b"yes", b"No", b"TRUE", b"false", b"on", b"OFF", b"1", b"0", b"y", b"2", b"truex"]


def ws(r):
    return r.choice([b"", b"", b" ", b"  ", b"\t", b" \t "])


def word(r):
    chars = b"abcXYZ019 _-./:;#=\"'[]"
    w = bytes(r.choice(chars) for _ in range(r.randrange(0, 12)))
    return w if r.random() < 0.02 else w.lstrip(b'" \t')   # rarely an open quote


def value(r):
    k = r.randrange(9)
    if k == 0:
        return b""
    if k == 1:
        return r.choice(NUMS)
    if k == 2:
        return r.choice(BOOLS)
    if k == 3:   # quoted, maybe with spaces and comment characters
        return b'"' + word(r).replace(b'"', b"") + b'"' + ws(r) + r.choice([b"", b"; c", b"#c"])
    if k == 4:   # comment characters that do / do not start a comment
        return word(r) + r.choice([b" ;c", b";c", b"#x", b" # c", b"\t;"]) + word(r)
    return word(r)


def gen(r, bad):
    lines = []
    for _ in range(r.randrange(0, 40)):
        k = r.randrange(10)
        if k == 0:
            lines.append(ws(r))
        elif k == 1:
            lines.append(ws(r) + r.choice([b";", b"#"]) + word(r))
        elif k == 2:
            lines.append(ws(r) + b"[" + ws(r) + r.choice(SECS) + ws(r) + b"]" + ws(r)
                         + r.choice([b"", b"", b"; c", b"#c"]))
        else:
            lines.append(ws(r) + r.choice(KEYS) + ws(r) + b"=" + ws(r) + value(r) + ws(r))
    if bad:
        lines.insert(r.randrange(len(lines) + 1), r.choice([
            b"[unclosed", b"no equals here", b" = value", b"[]", b"[ \t]", b"[a] junk",
            b'k = "unterminated', b'k = "x" junk', b"k = a\0b", b"\0", b"[a]x"]))
    eol = r.choice([b"\n", b"\r\n", None])
    out = b""
    for ln in lines:
        out += ln + (eol if eol else r.choice([b"\n", b"\r\n"]))
    if lines and r.random() < 0.3:
        out = out[:-len(b"\r\n") if out.endswith(b"\r\n") else -1]   # no final newline
    if r.random() < 0.1:
        out = b"\xef\xbb\xbf" + out
    return out


def queries(r, ents):
    keys = list(ents)
    q, want = [], []
    for _ in range(r.randrange(5, 25)):
        if keys and r.random() < 0.7:
            sec, key = r.choice(keys)
        else:
            sec, key = r.choice(SECS + [b""]), r.choice(KEYS)
        if b"\t" in sec or b"\t" in key:
            continue
        kind = r.choice("gnb")
        v = ents.get((sec, key))
        if kind == "g":
            q.append(b"g\t%s\t%s" % (sec, key))
            want.append(b"g none" if v is None else b"g =" + v)
        else:
            d = r.choice([0, -5, 7, 2**63 - 1, -2**63])
            q.append(b"%s\t%s\t%s\t%d" % (kind.encode(), sec, key, d))
            got = None if v is None else (num(v) if kind == "n" else boolean(v))
            want.append(b"%s %d %d" % (kind.encode(), d if got is None else got,
                                        0 if got is None else 1))
    return q, want


def main():
    prog, tmp, seed, count = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    r = random.Random(seed)
    bad_files = errors = keys = 0
    for i in range(count):
        data = gen(r, r.random() < 0.3)
        path, qpath = os.path.join(tmp, "t.ini"), os.path.join(tmp, "t.q")
        open(path, "wb").write(data)
        res = parse(data)
        if res[0] == "error":
            errors += 1
            want, q = [b"error -22 %d" % res[1]], []
        else:
            ents = res[1]
            keys += len(ents)
            want = [b"count %d" % len(ents)] + \
                   [s + b"\x1f" + k + b"\x1f" + v + b"\x1f%d" % n for (s, k), (v, n) in ents.items()]
            q, qw = queries(r, {sk: vn[0] for sk, vn in ents.items()})
            want += qw
        open(qpath, "wb").write(b"\n".join(q) + (b"\n" if q else b""))
        for mode in ("load", "parse"):
            p = subprocess.run([prog, mode, path, qpath], capture_output=True)
            exp = b"\n".join(want) + b"\n"
            if p.returncode != 0 or p.stdout != exp:
                bad_files += 1
                print("file %d (%s): rc=%d %s\n--- input:\n%r\n--- got:\n%s\n--- want:\n%s"
                      % (i, mode, p.returncode, p.stderr.decode(errors="replace")[:200],
                         data, p.stdout.decode(errors="replace")[:1500],
                         exp.decode(errors="replace")[:1500]))
                if bad_files > 3:
                    sys.exit(1)
    if bad_files:
        sys.exit(1)
    print("%d files (%d with an error line, %d keys): same as the model" % (count, errors, keys))
    # the rest of a missing file: -ENOENT, line 0
    p = subprocess.run([prog, "load", os.path.join(tmp, "missing.ini")], capture_output=True)
    if p.stdout != b"error -2 0\n":
        print("missing file: %r" % p.stdout)
        sys.exit(1)


if __name__ == "__main__":
    main()
