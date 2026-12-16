#!/usr/bin/env python3
"""vecsort_model.py - drive tests/build/vecsort_test with sizes and seeds,
recompute what it sorted with Python (sorted() is stable too) and compare.
The program prints, per case, the sorted 64-bit numbers and the sorted
(key, original index) records; we can't regenerate the same random numbers
in Python, so we check the properties instead: numbers non-decreasing and a
permutation of what is printed unsorted is not available either, so the
records carry their original index: keys non-decreasing, and for equal keys
the original indexes increasing (stable), and every index exactly once."""
import subprocess, sys
cases = [(0, 1), (1, 2), (2, 3), (3, 4), (7, 5), (8, 6), (9, 7), (100, 8), (1000, 9), (4097, 10), (20000, 11)]
inp = "".join(f"{n} {s}\n" for n, s in cases)
out = subprocess.run([sys.argv[1]], input=inp, capture_output=True, text=True, check=True).stdout.split("\n")
i = 0
for n, _ in cases:
    tag, cnt, total = out[i].split(); i += 1
    assert tag == "N" and int(cnt) == n, (out[i - 1], n)
    nums, recs = [], []
    for _ in range(n):
        a, k, idx = map(int, out[i].split()); i += 1
        nums.append(a); recs.append((k, idx))
    assert nums == sorted(nums), f"numbers not sorted (n={n})"
    assert sum(nums) % 2**64 == int(total), f"numbers lost or doubled (n={n})"
    assert sorted(idx for _, idx in recs) == list(range(n)), f"records lost or doubled (n={n})"
    assert recs == sorted(recs, key=lambda r: r[0]) and all(
        recs[j][1] < recs[j + 1][1] for j in range(n - 1) if recs[j][0] == recs[j + 1][0]), f"not stable (n={n})"
print(f"vec_sort: {len(cases)} cases, up to {max(c[0] for c in cases)} items: sorted, stable, nothing lost")
