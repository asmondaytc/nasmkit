#!/usr/bin/env python3
"""readline_model.py SEED OUTPREFIX - random input + the pieces read_line
must return for it (64 KiB buffer: longer lines come in 65536-byte pieces)."""
import random, sys
R = random.Random(int(sys.argv[1])); pre = sys.argv[2]
B = 65536
parts = []
for _ in range(R.randint(1, 40)):
    L = R.choice([0, 1, 5, 80, R.randint(0, 300), B - 1, B, B + 1, 2 * B + 7, R.randint(0, 200000)])
    parts.append(bytes(R.randint(32, 126) for _ in range(L)))
data = b"\n".join(parts)
if R.random() < 0.5: data += b"\n"
open(pre + ".in", "wb").write(data)
out = []
lines = data.split(b"\n")
last_has_nl = data.endswith(b"\n")
if last_has_nl: lines = lines[:-1]
for i, line in enumerate(lines):
    has_nl = i < len(lines) - 1 or last_has_nl
    while len(line) >= B:
        out.append(f"{B} 0 {sum(line[:B])}"); line = line[B:]
    if has_nl:
        out.append(f"{len(line)} 1 {sum(line)}")
    elif line:
        out.append(f"{len(line)} 0 {sum(line)}")
open(pre + ".expected", "w").write("\n".join(out) + ("\n" if out else ""))
