#!/usr/bin/env python3
"""sort_model.py PROGRAM - run tests/build/sort_test on many cases and check
every result: sorted by key, every item exactly once with all its bytes,
and for vec_sort (mode 0) equal keys in their original order."""
import random, subprocess, sys
R = random.Random(42)
cases = []
for mode in (0, 1, 2, 3):
    for n in list(range(0, 21)) + [31, 32, 33, 100, 1000, 4097]:
        for pattern in (0, 1, 2, 3, 4):
            cases.append((mode, n, R.randint(1, 10**6), pattern, R.choice([16, 24, 27, 104])))
    for pattern in (0, 1, 2, 3, 4):
        cases.append((mode, 100000, R.randint(1, 10**6), pattern, 24))
inp = "".join(f"{m} {n} {s} {p} {e}\n" for m, n, s, p, e in cases)
out = subprocess.run([sys.argv[1]], input=inp, capture_output=True, text=True, check=True).stdout.split("\n")
i, bad = 0, []
for mode, n, seed, pattern, es in cases:
    assert out[i] == f"N {n}", (out[i], n); i += 1
    items = [tuple(map(int, out[i + k].split())) for k in range(n)]
    i += n
    keys = [k for k, _, _ in items]
    what = f"mode {mode} n {n} pattern {pattern} esize {es}"
    if keys != sorted(keys): bad.append("not sorted: " + what)
    if sorted(x for _, x, _ in items) != list(range(n)): bad.append("items lost or doubled: " + what)
    if not all(ok for _, _, ok in items): bad.append("bytes did not move with their item: " + what)
    if mode == 0 and any(items[k][0] == items[k + 1][0] and items[k][1] > items[k + 1][1] for k in range(n - 1)):
        bad.append("not stable: " + what)
if bad:
    print("\n".join(bad[:10])); sys.exit(1)
print(f"vec_sort / vec_sort_unstable: {len(cases)} cases (up to 100000 items, all keys equal, sorted, reversed,"
      " item sizes 16-104, heapsort forced): sorted, nothing lost, every byte moved, vec_sort stable")
