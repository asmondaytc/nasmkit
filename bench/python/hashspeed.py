#!/usr/bin/env python3
"""hashspeed.py - the same bytes and output as bench/asm/hashspeed.asm.
SHA-256 with hashlib over 1 GiB; XXH64 in plain Python only over 16 MiB
(1 GiB would take minutes), its speed measured there."""
import hashlib, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dupes import Xxh64

MIB = 1 << 20
x, block = 1, bytearray(MIB)
for i in range(MIB):
    x = (x * 6364136223846793005 + 1442695040888963407) & 0xFFFFFFFFFFFFFFFF
    block[i] = x >> 56
buf = bytes(block) * 1024
h = Xxh64()
t0 = time.perf_counter_ns()
h.update(buf[:16 * MIB])
d = h.digest()
ns = time.perf_counter_ns() - t0
print(f"xxh64_16M {d:016x}")
print(f"xxh64 - {16 * MIB * 1000 // ns}")
t0 = time.perf_counter_ns()
md = hashlib.sha256(buf).digest()
ns = time.perf_counter_ns() - t0
print(f"sha256 {md[:8].hex()} {len(buf) * 1000 // ns}")
