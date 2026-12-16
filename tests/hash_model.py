#!/usr/bin/env python3
"""hash_model.py - check hash.inc (tests/build/hash_test) against Python.

  python3 -I tests/hash_model.py BIN SCRATCHDIR SEED batch
      SHA-256 (hashlib) and xxh64 (tests/xxh64_ref.py) on thousands of
      random lengths and seeds, NIST vectors, block edges, 1 MiB; one shot
      and streamed in random pieces; SHA-256 with the plain routine, with
      SHA-NI (if the CPU has it) and with NK_NO_SHANI=1.
  python3 -I tests/hash_model.py BIN SCRATCHDIR SEED files
      xxh64_file / sha256_file on files of many sizes, with limits; a
      missing file (-ENOENT) and a directory (-EISDIR).
Prints a summary line; exit status 1 on any difference.
"""
import hashlib
import os
import random
import struct
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from xxh64_ref import xxh64  # noqa: E402

BIN, SCRATCH, SEED, WHAT = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
rng = random.Random(SEED)
problems = []

NIST = [  # FIPS 180-2 appendix B / NIST example values
    (b"abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
    (b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
     "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
    (b"a" * 1000000, "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"),
    (b"", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
]


def pieces(n):
    """random chunk sizes adding up to n (some 0, some tiny, some big)"""
    out = []
    left = n
    style = rng.randrange(4)
    while left > 0:
        if style == 0:
            c = left
        elif style == 1:
            c = rng.randrange(0, 4)
        elif style == 2:
            c = rng.randrange(0, 80)
        else:
            c = rng.randrange(0, left + 1)
        c = min(c, left)
        out.append(c)
        left -= c
    if rng.randrange(5) == 0:
        out.insert(rng.randrange(len(out) + 1), 0)
    return out


def record(op, seed, data, chunks=None):
    if chunks is None:
        chunks = pieces(len(data))
    return (op.encode() + struct.pack("<QQI", seed, len(data), len(chunks))
            + struct.pack("<%dI" % len(chunks), *chunks) + data)


def batch():
    recs, want = [], []
    # SHA-256
    shalens = [rng.randrange(0, 5001) for _ in range(2500)]
    shalens += [0, 1, 55, 56, 57, 63, 64, 65, 119, 120, 127, 128, 129, 1 << 20]
    for n in shalens:
        d = rng.randbytes(n)
        recs.append(record("s", 0, d))
        want.append(("sha len %d" % n, hashlib.sha256(d).hexdigest()))
    for d, h in NIST:
        if hashlib.sha256(d).hexdigest() != h:
            problems.append("hashlib disagrees with NIST?")
        recs.append(record("s", 0, d))
        want.append(("NIST %r..." % d[:8], h))
    # xxh64
    xlens = [rng.randrange(0, 5001) for _ in range(2500)]
    xlens += list(range(0, 70)) + [100000]
    for n in xlens:
        d = rng.randbytes(n)
        seed = rng.choice([0, 1, rng.getrandbits(64), rng.getrandbits(32), (1 << 64) - 1])
        recs.append(record("x", seed, d))
        want.append(("xxh len %d seed %x" % (n, seed), "%016x" % xxh64(d, seed)))
    recs.append(record("x", 0, b""))
    want.append(("xxh empty", "ef46db3751d8e999"))
    path = os.path.join(SCRATCH, "hash_batch.bin")
    with open(path, "wb") as f:
        f.write(b"".join(recs))

    have_ni = None
    runs = [("plain", {}, "1"), ("ni", {}, None), ("auto", {"NK_NO_SHANI": "1"}, "1"),
            ("auto", {"NK_NO_SHANI": "0"}, None)]
    for impl, env, want_impl in runs:
        e = dict(os.environ)
        e.update(env)
        out = subprocess.run([BIN, "batch", path, impl], capture_output=True, text=True,
                             env=e).stdout.splitlines()
        tag = impl + (" " + " ".join("%s=%s" % kv for kv in env.items()) if env else "")
        if not out or not out[0].startswith("impl "):
            problems.append("%s: no output" % tag)
            continue
        got_impl = out[0].split()[1]
        if impl == "ni":
            have_ni = got_impl == "2"
        if want_impl is None:
            want_impl = "2" if have_ni else "1"
        if got_impl != want_impl:
            problems.append("%s: impl %s, want %s" % (tag, got_impl, want_impl))
        lines = out[1:]
        if len(lines) != len(want):
            problems.append("%s: %d results for %d records" % (tag, len(lines), len(want)))
        for (name, h), line in zip(want, lines):
            parts = line.split()
            if parts != [h, h]:
                problems.append("%s: %s: got %s want %s" % (tag, name, line, h))
                if len(problems) > 20:
                    return
    nsha = len(shalens) + len(NIST)
    print("hash batch: %d SHA-256 x 4 runs (SHA-NI %s), %d xxh64, one shot + streamed: %d problems"
          % (nsha, "used" if have_ni else "not available", len(xlens) + 1, len(problems)))


def files():
    d = os.path.join(SCRATCH, "hashfiles")
    os.makedirs(d, exist_ok=True)
    n = 0
    for size in [0, 1, 4095, 4096, 4097, 65535, 65536, 65537, 10 << 20]:
        data = rng.randbytes(size)
        p = os.path.join(d, "f%d" % size)
        with open(p, "wb") as f:
            f.write(data)
        for limit in sorted({-1, 0, 1, 4096, 65536, 65537, size, size + 1, max(size - 1, 0),
                             size // 2}):
            out = subprocess.run([BIN, "file", p, str(limit)], capture_output=True,
                                 text=True).stdout
            part = data if limit < 0 else data[:limit]
            want = "xxh 0 %016x\nsha 0 %s\n" % (xxh64(part), hashlib.sha256(data).hexdigest())
            n += 1
            if out != want:
                problems.append("file size %d limit %d: %r, want %r" % (size, limit, out, want))
    for p, err in [(os.path.join(d, "missing"), -2), (d, -21)]:
        out = subprocess.run([BIN, "file", p, "-1"], capture_output=True, text=True).stdout
        want = "xxh %d 0000000000000000\nsha %d \n" % (err, err)
        n += 1
        if out != want:
            problems.append("%s: %r, want %r" % (p, out, want))
    print("hash files: %d cases (sizes 0..10 MiB, limits, ENOENT, EISDIR): %d problems"
          % (n, len(problems)))


if WHAT == "batch":
    batch()
else:
    files()
for p in problems[:20]:
    print("  " + p)
sys.exit(1 if problems else 0)
