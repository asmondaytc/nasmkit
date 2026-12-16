#!/usr/bin/env python3
"""small_model.py - fmt_size / buf_size (fmt.inc, buf.inc) against Python.

  small_model.py PROGRAM [SEED]

PROGRAM is tests/build/small_test; it reads sizes on stdin and prints
"FMT|LEN|BUF" per size. The values: every size up to 3000, every unit's
boundaries (1024^k - 2 .. 1024^k + 2), the sizes around every rounding step
of the tenths in every unit, the largest 64-bit values, and random sizes of
every magnitude. Prints nothing and exits 0 when all agree.
"""
import random, subprocess, sys

UNITS = ["KiB", "MiB", "GiB", "TiB", "PiB", "EiB"]
MAX = (1 << 64) - 1


def fmt_size(n):
    """The documented rule (docs/04 Macros/fmt/fmt_size.md)."""
    if n < 1024:
        return "%d B" % n
    k = 1
    while k < 6 and n >= 1024 ** (k + 1):
        k += 1
    unit = 1024 ** k
    tenths = (n * 10 + unit // 2) // unit       # nearest, a half rounds up
    if tenths >= 10240:                         # 1024.0 of a unit: the next
        k, tenths = k + 1, 10
    return "%d.%d %s" % (tenths // 10, tenths % 10, UNITS[k - 1])


def values(seed):
    rnd = random.Random(seed)
    vals = set(range(3001))
    for k in range(1, 7):
        unit = 1024 ** k
        for d in range(-2, 3):
            vals.add(unit + d)
        # where the tenths step: n * 10 + unit / 2 = t * unit
        for t in list(range(1, 130)) + list(range(10180, 10241)) + [rnd.randrange(10, 10240) for _ in range(40)]:
            edge = (t * unit - unit // 2 + 9) // 10
            for d in (-1, 0, 1):
                vals.add(edge + d)
    for d in range(0, 40):
        vals.add(MAX - d)
    for _ in range(4000):
        bits = rnd.randrange(1, 65)
        vals.add(rnd.getrandbits(bits))
    return sorted(v for v in vals if 0 <= v <= MAX)


def main():
    prog = sys.argv[1]
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    vals = values(seed)
    out = subprocess.run([prog, "sizes"], input="".join("%d\n" % v for v in vals),
                         capture_output=True, text=True, timeout=60)
    lines = out.stdout.split("\n")
    if out.returncode != 0 or len(lines) != len(vals) + 1:
        print("program failed: rc=%d, %d lines for %d values\n%s" % (out.returncode, len(lines) - 1, len(vals), out.stderr))
        return 1
    bad = 0
    for v, line in zip(vals, lines):
        want = fmt_size(v)
        got = "%s|%d|%s" % (want, len(want), want)
        if line != got or len(want) > 10:
            bad += 1
            if bad <= 10:
                print("%d: got %r, want %r" % (v, line, got))
    if bad:
        print("%d of %d sizes differ" % (bad, len(vals)))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
