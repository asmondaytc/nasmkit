#!/usr/bin/env python3
"""utf8_model.py SEED OUT.bin - random bytes (valid UTF-8 mixed with every
kind of broken sequence) to OUT.bin, and on stdout what utf8_decode must
return for them, one "cp len" line (hex code point) per character."""
import random, sys
R = random.Random(int(sys.argv[1]))
parts = []
for _ in range(4000):
    k = R.random()
    if k < 0.5:                                   # a valid character
        cp = R.choice([R.randint(1, 0x7F), R.randint(0x80, 0x7FF), R.randint(0x800, 0xFFFF),
                       R.randint(0x10000, 0x10FFFF)])
        if 0xD800 <= cp <= 0xDFFF: cp = 0x41
        parts.append(chr(cp).encode())
    elif k < 0.7:                                 # random bytes
        parts.append(bytes(R.randint(1, 255) for _ in range(R.randint(1, 4))))
    else:                                         # specific invalid forms
        parts.append(R.choice([b"\xc0\x80", b"\xc1\xbf", b"\xe0\x80\x80", b"\xed\xa0\x80",
                               b"\xf0\x80\x80\x80", b"\xf4\x90\x80\x80", b"\xf5\x80\x80\x80",
                               b"\xe2\x82", b"\xf0\x9f\x98", b"\x80", b"\xbf", b"\xff"]))
data = b"".join(parts)
open(sys.argv[2], "wb").write(data)
def decode(b, i):
    c = b[i]
    if c < 0x80: return c, 1
    if 0xC2 <= c <= 0xDF: n, cp = 2, c & 0x1F
    elif 0xE0 <= c <= 0xEF: n, cp = 3, c & 0x0F
    elif 0xF0 <= c <= 0xF4: n, cp = 4, c & 0x07
    else: return 0xFFFD, 1
    for k in range(1, n):
        if i + k >= len(b) or b[i + k] & 0xC0 != 0x80: return 0xFFFD, 1
        cp = cp << 6 | b[i + k] & 0x3F
    if n == 3 and (cp < 0x800 or 0xD800 <= cp <= 0xDFFF): return 0xFFFD, 1
    if n == 4 and not 0x10000 <= cp <= 0x10FFFF: return 0xFFFD, 1
    # a valid sequence must also be what Python decodes
    assert b[i:i + n].decode() == chr(cp)
    return cp, n
i, out = 0, []
while i < len(data):
    cp, n = decode(data, i); out.append(f"{cp:x} {n}"); i += n
print("\n".join(out))
