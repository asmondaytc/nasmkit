#!/usr/bin/env python3
"""xxh64_ref.py - XXH64 in pure Python, written from the xxHash
specification (doc/xxhash_spec.md in github.com/Cyan4973/xxHash), used to
check lib/hash.asm. Slow (a few MB/s) but plain.

  python3 -I tests/xxh64_ref.py            self-test against known values
  python3 -I tests/xxh64_ref.py FILE [SEED]   print the hash of FILE
"""
import sys

M = (1 << 64) - 1
P1 = 0x9E3779B185EBCA87
P2 = 0xC2B2AE3D27D4EB4F
P3 = 0x165667B19E3779F9
P4 = 0x85EBCA77C2B2AE63
P5 = 0x27D4EB2F165667C5


def rotl(x, r):
    return ((x << r) | (x >> (64 - r))) & M


def round_(acc, lane):
    acc = (acc + lane * P2) & M
    return (rotl(acc, 31) * P1) & M


def merge(acc, v):
    acc ^= round_(0, v)
    return (acc * P1 + P4) & M


def xxh64(data, seed=0):
    seed &= M
    n = len(data)
    i = 0
    if n >= 32:
        v = [(seed + P1 + P2) & M, (seed + P2) & M, seed, (seed - P1) & M]
        while i + 32 <= n:
            for k in range(4):
                v[k] = round_(v[k], int.from_bytes(data[i + 8 * k:i + 8 * k + 8], "little"))
            i += 32
        h = (rotl(v[0], 1) + rotl(v[1], 7) + rotl(v[2], 12) + rotl(v[3], 18)) & M
        for k in range(4):
            h = merge(h, v[k])
    else:
        h = (seed + P5) & M
    h = (h + n) & M
    while i + 8 <= n:
        h ^= round_(0, int.from_bytes(data[i:i + 8], "little"))
        h = (rotl(h, 27) * P1 + P4) & M
        i += 8
    if i + 4 <= n:
        h ^= (int.from_bytes(data[i:i + 4], "little") * P1) & M
        h = (rotl(h, 23) * P2 + P3) & M
        i += 4
    while i < n:
        h ^= (data[i] * P5) & M
        h = (rotl(h, 11) * P1) & M
        i += 1
    h ^= h >> 33
    h = (h * P2) & M
    h ^= h >> 29
    h = (h * P3) & M
    h ^= h >> 32
    return h


def sanity_buffer(n):
    """The test buffer of xxHash's own sanity checks (xxhsum -b)."""
    out = bytearray(n)
    gen = 2654435761
    for i in range(n):
        out[i] = gen >> 56
        gen = (gen * 11400714785074694797) & M
    return bytes(out)


# (data, seed, hash) published by xxHash (README, sanity checks)
KNOWN = [
    (b"", 0, 0xEF46DB3751D8E999),
    (b"abc", 0, 0x44BC2CF5AD770999),
]
SANITY = [  # (length of the sanity buffer, seed, hash)
    (0, 0, 0xEF46DB3751D8E999), (0, 2654435761, 0xAC75FDA2929B17EF),
    (1, 0, 0xE934A84ADB052768), (1, 2654435761, 0x5014607643A9B4C3),
    (4, 0, 0x9136A0DCA57457EE),
    (14, 0, 0x8282DCC4994E35C8), (14, 2654435761, 0xC3BD6BF63DEB6DF0),
    (222, 0, 0xB641AE8CB691C174), (222, 2654435761, 0x20CB8AB7AE10C14A),
]


def self_test():
    bad = 0
    cases = list(KNOWN) + [(sanity_buffer(n), s, h) for n, s, h in SANITY]
    for data, seed, want in cases:
        got = xxh64(data, seed)
        if got != want:
            print("xxh64_ref: len %d seed %d: %016x, want %016x" % (len(data), seed, got, want))
            bad += 1
    return bad, len(cases)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        with open(sys.argv[1], "rb") as f:
            print("%016x" % xxh64(f.read(), int(sys.argv[2], 0) if len(sys.argv) > 2 else 0))
    else:
        bad, n = self_test()
        print("%d of %d known values wrong" % (bad, n))
        sys.exit(1 if bad else 0)
