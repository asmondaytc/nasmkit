---
tags: [instruction, group/sse-arithmetic]
aliases: [MAXSD, MINSS, MAXSS]
---
# MINSD

Minimum (`minsd`) or maximum (`maxsd`) of two scalar doubles; `minss`/`maxss` for floats. They are defined as a compare and select, which gives specific, asymmetric results for NaN and for ±0: **when in doubt, the second operand (the source) is returned**.

**Forms:** `minsd xmm1, xmm2/m64` · `maxsd xmm1, xmm2/m64` · `minss`, `maxss` (`m32`) · VEX: `vminsd xmm1, xmm2, xmm3/m64` etc. · packed: `minpd`, `maxpd`, `minps`, `maxps` · **Extension:** SSE2 (`ss`: SSE; VEX: AVX)

## Operation
```text
minsd:   xmm1[63:0] := (xmm1[63:0] < src[63:0]) ? xmm1[63:0] : src[63:0]
maxsd:   xmm1[63:0] := (xmm1[63:0] > src[63:0]) ? xmm1[63:0] : src[63:0]
xmm1[127:64] unchanged
```
So if either value is NaN, or both are zeros (of any sign), the comparison is false and the **source** is returned.

## Flags
No `rflags` bits change. MXCSR: IE if either operand is NaN (quiet or signaling), DE.

## Examples
```nasm
    ; clamp xmm0 to [lo, hi]
    maxsd xmm0, [lo]
    minsd xmm0, [hi]
```

Checked in gdb:

| Instruction | `xmm1` (dst) | src | Result |
|---|---|---|---|
| `minsd` | NaN | 1.0 | 1.0 (source) |
| `minsd` | 1.0 | NaN | NaN (source) |
| `minsd` | +0.0 | −0.0 | −0.0 (source) |
| `minsd` | −0.0 | +0.0 | +0.0 (source) |
| `maxsd`, then `minsd` (the clamp above) | NaN | lo = 0.0, hi = 10.0 | 0.0 |

## Notes
- This is not C's `fmin`/`fmax`, which return the non-NaN operand when one is NaN regardless of order. The SSE instructions match the C expression `a < b ? a : b` exactly, which is what compilers emit for it.
- To get NaN-ignoring behaviour, put the value that may be NaN in the destination: `minsd xmm0(maybe NaN), xmm1` returns `xmm1` when `xmm0` is NaN.
- To make NaN propagate, check with `ucomisd xmm0, xmm0` + `jp` ([[COMISD]]), or combine with a `cmpunordsd` mask.
- AVX-512 adds `vrangesd` and AVX10.2 adds `vminmaxsd` with IEEE-754-2019 semantics; not on this CPU.
- Packed integer equivalents: `pminsd`, `pmaxub`… ([[SSE Integer Instructions]]).

## See also
- [[COMISD]], [[Floating-Point Comparisons]]
- [[Scalar Floating-Point Arithmetic#Special values]]
- [[Packed Floating-Point Arithmetic]]
