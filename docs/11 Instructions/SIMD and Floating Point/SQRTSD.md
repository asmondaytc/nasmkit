---
tags: [instruction, group/sse-arithmetic]
aliases: [SQRTSS]
---
# SQRTSD

Square root of a scalar double, correctly rounded. `sqrtss` does the same for floats. Unlike the arithmetic instructions, the result depends only on the **source**: the destination's low lane is overwritten, not used.

**Forms:** `sqrtsd xmm1, xmm2/m64` · `sqrtss xmm1, xmm2/m32` · VEX: `vsqrtsd xmm1, xmm2, xmm3/m64` (root of `xmm3`; upper bits from `xmm2`) · `vsqrtss` · **Extension:** SSE2 (`sqrtss`: SSE; VEX: AVX)

## Operation
```text
sqrtsd:  xmm1[63:0] := round(sqrt(src[63:0]));   xmm1[127:64] unchanged
sqrtss:  xmm1[31:0] := round(sqrt(src[31:0]));   xmm1[127:32] unchanged
```

## Flags
No `rflags` bits change. MXCSR: IE (negative operand), DE, PE.

## Examples
```nasm
    sqrtsd xmm1, [b]            ; xmm1 = sqrt(b), from memory
    sqrtsd xmm0, xmm0           ; in place

    ; hypotenuse: sqrt(x*x + y*y), x in xmm0, y in xmm1
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    sqrtsd xmm0, xmm0
```

| Input | Result |
|---|---|
| 4.0 | 2.0 |
| 2.0 | 1.4142135623730951 |
| −1.0 | `-nan` (default NaN, MXCSR.IE set) |
| −0.0 | −0.0 |
| +∞ | +∞ |

(checked on this machine; the full program is in [[Scalar Floating-Point Arithmetic#Special values]])

## Notes
- The result is the correctly rounded square root (IEEE 754 requires it), the same as C's `sqrt()`. Calling `sqrt` from libm costs a call; the instruction does it inline. gcc compiles `sqrt(x)` to `sqrtsd` plus a check for negative input (to set `errno`).
- `x*x + y*y` can overflow or underflow for very large or small values where the true hypotenuse is representable; libm's `hypot()` avoids that ([[ccallf]] has an example calling it).
- `sqrtsd xmm0, xmm1` keeps bits 127:64 of `xmm0`, creating a dependency on its old value. If that matters in a loop, use `sqrtsd xmm0, xmm0` or clear `xmm0` first.
- Latency about 15–20 cycles on current CPUs. `rsqrtss` (approximate 1/√x, 12 bits) is faster: see [[Packed Floating-Point Arithmetic#Approximations - rcpps and rsqrtps]].
- Packed: `sqrtpd`, `sqrtps`.

## See also
- [[DIVSD]], [[MULSD]]
- [[Scalar Floating-Point Arithmetic]]
- [[Doubles and SSE Registers]]
