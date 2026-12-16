#!/usr/bin/env python3
"""fmt_compare.py OUTDIR [SEED] - generate a program that prints many random
values through nasmkit's print, plus the output C/Python formatting gives.
run.sh builds the program and diffs the two."""
import random, struct, sys
out = sys.argv[1]
random.seed(int(sys.argv[2]) if len(sys.argv) > 2 else None)
lines, exp = [], []
ispecs = ["%d", "%u", "%x", "%X", "%o", "%b", "%12d", "%-12d|", "%012d",
          "%+d", "% d", "%.5d", "%08x"]
dspecs = ["%f", "%.0f", "%.1f", "%.2f", "%.3f", "%.9f", "%e", "%.2e",
          "%12.4f", "%-12.3f|", "%+.2f", "%010.3f"]
def pyint(spec, v):
    u = v % 2**64
    if "u" in spec: return spec.replace("u", "d") % u
    if "b" in spec: return spec.replace("b", "s") % format(u, "b")
    if any(c in spec for c in "xXo"): return spec % u
    return spec % v
ints = [0, 1, -1, 2**63 - 1, -2**63, 255, 1000000] + \
       [random.randint(-2**63, 2**63 - 1) for _ in range(40)] + \
       [random.randint(-9999, 9999) for _ in range(40)]
for v in ints:
    for sp in ispecs:
        lines.append(f'    mov rax, {v}\n    print "{sp}\\n", rax')
        exp.append(pyint(sp, v))
doubles = [0.0, -0.0, 0.5, 1.5, 2.5, 0.05, 0.125, 9.9999999, 1e15] + \
          [random.uniform(-1e6, 1e6) for _ in range(30)] + \
          [10 ** random.uniform(-8, 12) * random.choice([1, -1]) for _ in range(30)]
for v in doubles:
    bits = struct.unpack("<q", struct.pack("<d", v))[0]
    for sp in dspecs:
        lines.append(f'    mov rax, {bits}\n    print "{sp}\\n", rax')
        exp.append(sp % v)
open(f"{out}/cmp.asm", "w").write('%include "fmt.inc"\nsection .text\nglobal _start\n_start:\n'
                                  + "\n".join(lines) + "\n    sys_exit 0\n")
open(f"{out}/cmp.expected", "w").write("\n".join(exp) + "\n")
print(len(exp))
