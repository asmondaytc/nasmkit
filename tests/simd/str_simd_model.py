#!/usr/bin/env python3
"""str_simd_model.py PROGRAM SCRATCHDIR [SEED] - check the SSE2 nk_strlen,
nk_str_chr and nk_mem_eq against Python on random inputs and on strings
that end right before an unmapped page (see str_simd_test.asm).
Prints one summary line; exit status 0 if every case matched."""
import random, struct, subprocess, sys, pathlib

prog, scratch = sys.argv[1], pathlib.Path(sys.argv[2])
seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
rng = random.Random(seed)
cases, expect = [], []

def rand_bytes(n, alphabet):
    return bytes(rng.choice(alphabet) for _ in range(n))

def add(op, c, atend, fill, offa, offb, a, b, want):
    cases.append(struct.pack("<BBBBHHII", ord(op), c, atend, fill, offa, offb,
                             len(a), len(b)) + a + b)
    expect.append(str(want))

def strlen_case(body, atend, off, fill):
    a = body + b"\0"
    add("L", 0, atend, fill, off, 0, a, b"", len(body))

def chr_case(body, c, atend, off, fill):
    a = body + b"\0"
    i = a.find(bytes([c]))
    add("C", c, atend, fill, off, 0, a, b"", i)   # -1 if absent; c=0 finds NUL

def eq_case(a, b, atend, offa, offb):
    add("E", 0, atend, 0, offa, offb, a, b, int(a == b))

nonzero = list(range(1, 256))
small = list(b"abcx\x80\xff")             # few letters: c is often found
# 1. ends right before the guard page: every length 0..300 (every alignment)
for n in range(0, 301):
    strlen_case(rand_bytes(n, nonzero), 1, 0, rng.choice([0, 1]))
    chr_case(rand_bytes(n, small[1:]), ord("a"), 1, 0, 0)       # 'a' absent
    chr_case(rand_bytes(n, small), ord("x"), 1, 0, ord("x"))
    chr_case(rand_bytes(n, nonzero), 0, 1, 0, 0)
    x = rand_bytes(n, small)
    eq_case(x, x, 1, 0, 0)
    if n:
        y = bytearray(x); k = rng.randrange(n); y[k] ^= 1 << rng.randrange(8)
        eq_case(x, bytes(y), 1, 0, 0)
# 2. random positions, lengths up to 5000 (several pages)
for _ in range(3000):
    n = rng.choice([rng.randrange(40), rng.randrange(200), rng.randrange(5000)])
    off, offb = rng.randrange(4096), rng.randrange(4096)
    atend = int(rng.random() < 0.25)
    fill = rng.choice([0, ord("x")])
    kind = rng.randrange(3)
    if kind == 0:
        strlen_case(rand_bytes(n, nonzero), atend, off, fill)
    elif kind == 1:
        body = rand_bytes(n, rng.choice([small, nonzero]))
        chr_case(body, rng.choice([ord("x"), ord("a"), 0, 0xFF, rng.randrange(256)]), atend, off, fill)
    else:
        x = rand_bytes(n, rng.choice([small, list(range(256))]))
        y = bytearray(x)
        if n and rng.random() < 0.6:
            k = rng.choice([0, n - 1, rng.randrange(n), max(0, n - 16), min(n - 1, 15)])
            y[k] = (y[k] + 1 + rng.randrange(255)) % 256
        eq_case(x, bytes(y), atend, off, offb)

path = scratch / f"simd_cases_{seed}.bin"
path.write_bytes(b"".join(cases))
r = subprocess.run([prog, str(path)], capture_output=True, text=True, timeout=120)
got = r.stdout.splitlines()
bad = 0
for i, want in enumerate(expect):
    g = got[i] if i < len(got) else "(missing)"
    if g != want:
        bad += 1
        if bad <= 5:
            print(f"case {i} ({cases[i][0:1].decode()}): want {want}, got {g}")
tail = got[len(expect)] if len(got) > len(expect) else "(no register line)"
if r.returncode != 0 or bad or tail != "registers kept":
    print(f"FAILED: {bad} of {len(expect)} cases wrong, exit {r.returncode}, last line: {tail}")
    sys.exit(1)
print(f"{len(expect)} cases match Python; {tail}")
