#!/usr/bin/env python3
"""regex_model.py - regex.inc against Python's re module (bytes patterns).

  regex_model.py BINARY TMPDIR SEED random N   N random patterns, each on
                                               several random texts
  regex_model.py BINARY TMPDIR SEED long N     the same on texts of 100 to
                                               3000 bytes
  regex_model.py BINARY TMPDIR SEED fixed      hand-written cases: every
                                               syntax element, every error

Every case runs regex_search_from, regex_exec (all groups), regex_match
(the whole text) and regex_find_line in tests/build/regex_test, and the
results are compared with re.search(text, pos), m.span(i),
re.fullmatch(text) and re.search on each line. Prints "N cases, M
matched: ok" or the first differences, exit status 1.

The random grammar has everything regex.inc supports, also loops around
something that can match the empty string, like (a?)*, (|a)+ or
(?:\b|a){2,3}, and texts that end in a newline (for $). On long texts
Python's backtracking can take years on such loops: a case Python does
not finish in PY_LIMIT seconds is not compared with it; those cases must
still finish quickly here (all of them together in LONG_LIMIT seconds)
and agree with themselves (the span of regex_search = that of
regex_exec's group 0; the first matching line = the first line that
regex_search matches when given that line alone).
"""
import os
import random
import re
import signal
import struct
import subprocess
import sys
import time

ICASE, MULTI = 1, 2


def py_flags(flags):
    f = 0
    if flags & ICASE:
        f |= re.I
    if flags & MULTI:
        f |= re.M
    return f


def expected(pat, flags, text, frm):
    rx = re.compile(pat.encode('latin-1'), py_flags(flags))
    m = rx.search(text, frm)
    s = 'S 1 %d %d' % m.span() if m else 'S 0'
    if m:
        caps = []
        for g in range(rx.groups + 1):
            caps += list(m.span(g))
        x = 'X 1 ' + ' '.join(map(str, caps))
    else:
        x = 'X 0'
    f = 'F %d' % (1 if rx.fullmatch(text) else 0)
    lines = text.split(b'\n')
    if text.endswith(b'\n') or text == b'':
        lines.pop()
    l, off = 'L 0', 0
    for line in lines:
        if rx.search(line):
            l = 'L 1 %d %d' % (off, off + len(line))
            break
        off += len(line) + 1
    return ' '.join((s, x, f, l))


def record(pat, flags, text, frm):
    p = pat.encode('latin-1')
    return (struct.pack('<II', flags, len(p)) + p +
            struct.pack('<I', len(text)) + text + struct.pack('<I', frm))


class SlowPython(Exception):
    pass


def on_alarm(signum, frame):
    raise SlowPython()


PY_LIMIT = 0.2          # seconds for Python on one long case
LONG_LIMIT = 10.0       # seconds for regex_test on all the cases Python
                        # could not do


def expected_or_none(pat, flags, text, frm):
    """expected(), or None if Python backtracks for more than PY_LIMIT"""
    try:
        signal.setitimer(signal.ITIMER_REAL, PY_LIMIT)
        want = expected(pat, flags, text, frm)
        signal.setitimer(signal.ITIMER_REAL, 0)
        return want
    except SlowPython:          # (also if it comes just after: harmless)
        return None


def run(binary, tmp, cases):
    path = os.path.join(tmp, 'regex_batch.bin')
    with open(path, 'wb') as f:
        for pat, flags, text, frm in cases:
            f.write(record(pat, flags, text, frm))
    out = subprocess.run([binary, 'batch', path], capture_output=True,
                         timeout=600)
    if out.returncode != 0:
        print('regex_test failed: rc=%d %s' % (out.returncode,
              out.stderr.decode(errors='replace')[:2000]))
        sys.exit(1)
    return out.stdout.decode('latin-1').split('\n')[:-1]


# ------------------------------------------------------------ random ---
ALPHA = b'aabbc1 _A\n'
ATOMS = ['a', 'b', 'c', 'A', '1', ' ', '.', '[ab]', '[^a]', '[a-c]',
         '[^\\n]', '[_\\d]', '\\d', '\\w', '\\s', '\\W', '\\D', '\\S',
         '\\x61', '\\n', '\\.', '[]a]', '[a-]', 'x', '_']
ASSERTS = ['^', '$', '\\b', '\\B', '\\A', '\\Z']
QUANTS = ['*', '+', '?', '{2}', '{1,2}', '{0,2}', '{2,}', '{,2}', '{0}',
          '{1}', '{3,4}']


def gen_item(r, depth):
    """-> (text, nullable)"""
    k = r.random()
    if k < 0.12:
        return r.choice(ASSERTS), True
    if k < 0.3 and depth < 3:
        body, nul = gen_alt(r, depth + 1)
        return ('(' if r.random() < 0.7 else '(?:') + body + ')', nul
    atom, nul = r.choice(ATOMS), False
    return atom, nul


def gen_quant(r, item, nul):
    if r.random() < 0.55 or item in ASSERTS:
        return item, nul
    q = r.choice(QUANTS)
    lazy = '?' if r.random() < 0.25 else ''
    zero = q in ('*', '?', '{0,2}', '{,2}', '{0}')
    return item + q + lazy, nul or zero


def gen_cat(r, depth):
    parts, nul = [], True
    for _ in range(r.randint(0, 4) if depth else r.randint(1, 5)):
        it, n = gen_item(r, depth)
        it, n = gen_quant(r, it, n)
        parts.append(it)
        nul = nul and n
    return ''.join(parts), nul


def gen_alt(r, depth):
    c, nul = gen_cat(r, depth)
    alts = [c]
    while r.random() < 0.25:
        c2, n2 = gen_cat(r, depth)
        alts.append(c2)
        nul = nul or n2
    return '|'.join(alts), nul


def gen_text(r):
    n = r.choice([0, 1, 2, 3, 5, 8, 12, 20, 40])
    if LONG:
        n = r.randint(100, 3000)
    t = bytes(r.choice(ALPHA) for _ in range(n))
    if r.random() < 0.2:
        t += b'\n'                     # $ before a final newline
    return t


LONG = False     # texts of 100-3000 bytes


def random_cases(seed, n):
    r = random.Random(seed)
    cases = []
    while len(cases) < n * 4:
        pat, _ = gen_alt(r, 0)
        flags = r.choice([0, 0, ICASE, MULTI, ICASE | MULTI])
        try:
            re.compile(pat.encode('latin-1'), py_flags(flags))
        except re.error:
            continue
        for _ in range(4):
            t = gen_text(r)
            frm = 0 if r.random() < 0.7 else r.randint(0, len(t))
            cases.append((pat, flags, t, frm))
    return cases


# ------------------------------------------------------------- fixed ---
# (pattern, flags, text, from); compared with Python like the random ones
FIXED = [
    ('abc', 0, b'xxabcxx', 0), ('a.c', 0, b'a\nc abc', 0),
    ('[abc]+', 0, b'xxcabz', 0), ('[a-z]+', 0, b'AB cd', 0),
    ('[^a-z ]+', 0, b'ab CD12 x', 0), ('[]x]+', 0, b'a]x]b', 0),
    ('[^]x]', 0, b']]x-', 0), ('[a-]+', 0, b'x-a-b', 0),
    ('[\\]\\\\]+', 0, b'a]\\]b', 0), ('[\\t\\x41]+', 0, b'x\tAA\ty', 0),
    ('[\\d\\s]+', 0, b'ab 12 3c', 0), ('[\\W]+', 0, b'ab, -cd', 0),
    ('[\\b]', 0, b'a\x08b', 0), ('[.]', 0, b'ab.c', 0),
    ('\\d+', 0, b'abc 12345 x', 0), ('\\D+', 0, b'12ab34', 0),
    ('\\w+', 0, b'  foo_bar9 ', 0), ('\\W+', 0, b'ab  ,cd', 0),
    ('\\s+', 0, b'a \t\r\n\x0b\x0cb', 0), ('\\S+', 0, b'  ab ', 0),
    ('^ab', 0, b'ab ab', 0), ('^ab', 0, b'xab', 0),
    ('^b', MULTI, b'a\nb', 0), ('a$', 0, b'a\na', 0), ('a$', 0, b'a\n', 0),
    ('a$', MULTI, b'a\nb', 0), ('^$', MULTI, b'a\n\nb', 0),
    ('^$', 0, b'', 0), ('$', 0, b'abc', 0), ('^', MULTI, b'ab\n', 2),
    ('\\bfoo\\b', 0, b'afoo foo', 0), ('\\Boo\\B', 0, b'oo foox', 0),
    ('\\b', 0, b'', 0), ('\\B', 0, b'', 0), ('\\b', 0, b'  ', 0),
    ('\\Aab', MULTI, b'x\nab', 0), ('ab\\Z', MULTI, b'ab\nab', 0),
    ('(a)(b)?(c)', 0, b'ac', 0), ('(a|ab)(c|bcd)(d*)', 0, b'abcd', 0),
    ('(?:a|b)+(c)', 0, b'abbac', 0), ('((a)|b)+', 0, b'ab', 0),
    ('(a*)+?b', 0, b'aab', 0),
    ('a|ab', 0, b'ab', 0), ('ab|a', 0, b'ab', 0),
    ('a*', 0, b'baaa', 0), ('a+', 0, b'baaa', 0), ('a?b', 0, b'ab', 0),
    ('a*?b', 0, b'aaab', 0), ('a+?', 0, b'aaa', 0), ('a??b', 0, b'ab', 0),
    ('a{3}', 0, b'aaaaa', 0), ('a{2,}', 0, b'aaaaa', 0),
    ('a{,2}', 0, b'aaa', 0), ('a{2,3}', 0, b'aaaa', 0),
    ('a{2,3}?', 0, b'aaaa', 0), ('a{0}b', 0, b'ab', 0), ('a{,}', 0, b'aa', 0),
    ('a{', 0, b'a{', 0), ('a{x}', 0, b'a{x}', 0), ('a{1,2', 0, b'a{1,2', 0),
    ('{', 0, b'{', 0), ('a{}', 0, b'a{}', 0), ('}', 0, b'}', 0),
    ('x{1000}', 0, b'x' * 1001, 0), ('(ab){2}', 0, b'ababab', 0),
    ('\\.\\*\\+\\?\\(\\)\\[\\{\\|\\^\\$\\\\', 0, b'.*+?()[{|^$\\', 0),
    ('\\t\\n\\r\\f\\v', 0, b'\t\n\r\x0c\x0b', 0),
    ('\\x41\\x7a\\xff', 0, b'Az\xff', 0), ('\\-\\]\\}', 0, b'-]}', 0),
    ('ABC', ICASE, b'xaBc', 0), ('[a-c]+', ICASE, b'xABCa', 0),
    ('[^a]', ICASE, b'Aab', 0), ('[^A-Z]+', ICASE, b'abc12', 0),
    ('\\w+', ICASE, b'Hello', 0), ('k', ICASE, b'K', 0),
    ('[k-m]+', ICASE, b'KLM', 0),
    ('\xc3\xa9t\xc3\xa9', 0, 'un été'.encode(), 0),
    ('caf.', 0, 'café'.encode(), 0),
    ('', 0, b'abc', 0), ('', 0, b'', 0), ('|', 0, b'a', 0), ('()', 0, b'a', 0),
    ('(|a)', 0, b'a', 0), ('a|', 0, b'b', 0),
    ('b', 0, b'abab', 2), ('\\bb', 0, b'ab b', 1), ('^a', 0, b'aa', 1),
    ('^a', MULTI, b'a\na', 1), ('$', 0, b'ab', 2), ('x', 0, b'ab', 2),
    ('a.*b', 0, b'a12\n3b a5b', 0), ('foo\\d+', 0, b'x\nfoo\nfoo12\n', 0),
    ('foo', 0, b'one\ntwo foo\n', 0), ('FOO', ICASE, b'a\nb fOo\n', 0),
    ('^two', 0, b'one\ntwo\n', 0), ('one$', 0, b'one\ntwo\n', 0),
    ('o$', 0, b'one\ntwo\n', 0), ('\\d', 0, b'a\nb\n', 0),
    ('^$', 0, b'a\n\nb', 0), ('^$', 0, b'a\n', 0),
]

# loops around something that can match the empty string, and $ before a
# final newline: these were differences from Python before 0.4 (see
# "Python's rule" in docs/03 Layers/regex.inc.md)
FIXED += [
    ('(|a)*', 0, b'aa', 0), ('(a?)*', 0, b'aa', 0), ('(a*)*', 0, b'b', 0),
    ('(?:a|())*', 0, b'aa', 0), ('(|a)+', 0, b'aa', 0), ('(a|)+', 0, b'aa', 0),
    ('(|a)*?b', 0, b'aab', 0), ('(a|())+?$', 0, b'aa', 0),
    ('(a?){2,4}', 0, b'a', 0), ('(a?){2,4}b', 0, b'aab', 0),
    ('(?:(a)|b?){1,3}c', 0, b'bac', 0), ('(?:()|a){3}', 0, b'aa', 0),
    ('(a?)+?b', 0, b'aab', 0), ('((a?)*)*', 0, b'aab', 0),
    ('((a*)|b)*c', 0, b'abbac', 0), ('(?:(a)|(b)|())*', 0, b'abx', 0),
    ('(^)*', 0, b'a', 0), ('(?:^)*a', 0, b'a', 0), ('(\\b)+', 0, b'a', 0),
    ('(?:\\b|a){2,3}', 0, b'aa', 0), ('(?:$)?x', 0, b'x', 0),
    ('c$', 0, b'abc\n', 0), ('c\\Z', 0, b'abc\n', 0), ('$', 0, b'a\n', 0),
    ('$', 0, b'a\n\n', 0), ('\n$', 0, b'a\n\n', 0), ('a$\n', 0, b'a\n', 0),
    ('^$', 0, b'\n', 0), ('x$', 0, b'x\n', 1), ('$', 0, b'\n', 1),
    ('b$', MULTI, b'b\nb\n', 0), ('a\\Z', MULTI, b'a\n', 0),
]

# bad patterns: (pattern, offset, message)
ERRORS = [
    ('a(b', 1, 'missing )'), ('(()', 0, 'missing )'),
    ('ab)', 2, 'unmatched )'), (')', 0, 'unmatched )'),
    ('[ab', 0, 'missing ]'), ('x[]', 1, 'missing ]'), ('[^', 0, 'missing ]'),
    ('*a', 0, 'nothing to repeat'), ('a|+', 2, 'nothing to repeat'),
    ('(?', 0, 'unknown (? group (only (?: is supported)'),
    ('(?=a)', 0, 'unknown (? group (only (?: is supported)'),
    ('?', 0, 'nothing to repeat'), ('{2}', 0, 'nothing to repeat'),
    ('^*', 1, 'nothing to repeat'), ('a\\b+', 3, 'nothing to repeat'),
    ('(*)', 1, 'nothing to repeat'),
    ('a**', 2, 'multiple repeat'), ('a+*', 2, 'multiple repeat'),
    ('a*++', 2, 'multiple repeat'), ('a{2}{3}', 4, 'multiple repeat'),
    ('a*??', 3, 'multiple repeat'),
    ('a{1001}', 1, 'repeat count too big (max 1000)'),
    ('a{1,1001}', 1, 'repeat count too big (max 1000)'),
    ('a{99999999999}', 1, 'repeat count too big (max 1000)'),
    ('a{3,2}', 1, 'repeat min is greater than max'),
    ('[z-a]', 1, 'bad range in [ ]'), ('[\\d-z]', 1, 'bad range in [ ]'),
    ('[a-\\w]', 1, 'bad range in [ ]'),
    ('\\q', 0, 'bad escape'), ('a\\G', 1, 'bad escape'),
    ('[\\q]', 1, 'bad escape'), ('[\\1]', 1, 'bad escape'),
    ('\\x4', 0, 'bad \\x escape (needs two hex digits)'),
    ('\\xg0', 0, 'bad \\x escape (needs two hex digits)'),
    ('[\\x]', 1, 'bad \\x escape (needs two hex digits)'),
    ('ab\\', 2, 'pattern ends with \\'), ('[a\\', 2, 'pattern ends with \\'),
    ('(a)\\1', 3, 'backreferences are not supported'),
    ('(' * 1001 + ')' * 1001, 1000, 'too deeply nested'),
    ('(x{1000}){1000}', 0, 'pattern too big'),
    ('(a{1000}){100}', 0, 'pattern too big'),
]


def main():
    binary, tmp, seed, what = sys.argv[1:5]
    seed = int(seed)
    global LONG
    if what in ('random', 'long'):
        LONG = what == 'long'
        cases = random_cases(seed, int(sys.argv[5]))
    else:
        cases = list(FIXED)
    signal.signal(signal.SIGALRM, on_alarm)
    wants = [expected_or_none(*c) for c in cases]
    slow = [c for c, w in zip(cases, wants) if w is None]
    cases = [c for c, w in zip(cases, wants) if w is not None]
    wants = [w for w in wants if w is not None]
    got = run(binary, tmp, cases)
    bad, matched = [], 0
    if slow:
        bad += check_slow(binary, tmp, slow)
    for (pat, flags, text, frm), want, line in zip(cases, wants, got):
        if want.startswith('S 1'):
            matched += 1
        if line != want:
            bad.append('pattern %r flags %d text %r from %d\n  want %s\n  got  %s'
                       % (pat, flags, text, frm, want, line))
    if len(got) != len(cases):
        bad.append('%d results for %d cases' % (len(got), len(cases)))
    if what == 'fixed':
        cases = [(p, 0, b'', 0) for p, _, _ in ERRORS]
        got = run(binary, tmp, cases)
        for (p, off, msg), line in zip(ERRORS, got):
            want = 'E %d %s' % (off, msg)
            if line != want:
                bad.append('bad pattern %r: want %r, got %r' % (p[:40], want, line))
        matched_n = len(FIXED) + len(ERRORS)
    else:
        matched_n = len(cases)
    if bad:
        print('%d differences:' % len(bad))
        print('\n'.join(bad[:12]))
        sys.exit(1)
    print('%d cases, %d matched: ok' % (matched_n, matched) +
          (' (%d too slow for Python: linear here, consistent)' % len(slow)
           if slow else ''))


def check_slow(binary, tmp, slow):
    """The cases Python did not finish: quickly done here, and the
    search, exec and find_line results agree with each other"""
    t0 = time.monotonic()
    got = run(binary, tmp, slow)
    took = time.monotonic() - t0
    bad = []
    if took > LONG_LIMIT:
        bad.append('%d cases too slow for Python took %.1f s here (limit %.0f)'
                   % (len(slow), took, LONG_LIMIT))
    # each line alone, for the first matching line
    lcases, where = [], []
    for k, (pat, flags, text, frm) in enumerate(slow):
        lines = text.split(b'\n')
        if text.endswith(b'\n') or text == b'':
            lines.pop()
        off = 0
        for line in lines:
            lcases.append((pat, flags, line, 0))
            where.append((k, off, off + len(line)))
            off += len(line) + 1
    lgot = run(binary, tmp, lcases)
    first = {}
    for (k, a, b), line in zip(where, lgot):
        if k not in first and line.startswith('S 1'):
            first[k] = 'L 1 %d %d' % (a, b)
    for k, ((pat, flags, text, frm), line) in enumerate(zip(slow, got)):
        f = line.split()
        s = f[:f.index('X')]
        x = f[f.index('X'):f.index('F')]
        l = ' '.join(f[f.index('L'):])
        ok = s[1] == x[1] and (s[1] == '0' or s[2:4] == x[2:4])
        ok = ok and l == first.get(k, 'L 0')
        if not ok:
            bad.append('pattern %r flags %d text %r from %d (too slow for Python):'
                       ' inconsistent\n  got %s\n  lines alone: %s'
                       % (pat, flags, text[:60], frm, line, first.get(k, 'L 0')))
    return bad


if __name__ == '__main__':
    main()
