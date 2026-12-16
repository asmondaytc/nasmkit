---
tags: [instruction, group/sse-arithmetic]
aliases: [DIVSS]
---
# DIVSD

Divide scalar doubles: `xmm1 = xmm1 / src` in the low 64 bits. `divss` does the same for floats. Division by zero does not trap by default: it gives ±infinity (or NaN for 0/0).

**Forms:** `divsd xmm1, xmm2/m64` · `divss xmm1, xmm2/m32` · VEX: `vdivsd xmm1, xmm2, xmm3/m64` (`xmm2 / xmm3`) · `vdivss` · **Extension:** SSE2 (`divss`: SSE; VEX: AVX)

## Operation
```text
divsd:   xmm1[63:0] := round(xmm1[63:0] / src[63:0]);   xmm1[127:64] unchanged
divss:   xmm1[31:0] := round(xmm1[31:0] / src[31:0]);   xmm1[127:32] unchanged
```

## Flags
No `rflags` bits change. MXCSR: ZE (finite / 0), IE (0/0, inf/inf), DE, OE, UE, PE.

## Examples
```nasm
    movsd xmm0, [a]
    divsd xmm0, [b]             ; xmm0 = a / b

    mov rax, 1000
    cvtsi2sd xmm1, rax
    divsd xmm0, xmm1            ; divide by an integer: convert it first
```

Checked in gdb and with `printf` ([[Scalar Floating-Point Arithmetic#Special values]] has the full program):

| Operation | Result |
|---|---|
| `1.0 / 0.0` | `inf` (MXCSR.ZE set) |
| `-1.0 / 0.0` | `-inf` |
| `1.0 / -0.0` | `-inf` |
| `0.0 / 0.0` | `-nan` (the default NaN, bits `FFF8000000000000`; MXCSR.IE set) |
| `3.0 / 10.0` | `0.29999999999999999` (the double nearest 0.3) |
| `3.0 * 0.1` | `0.30000000000000004` (not the same) |

## Notes
- **No exception, no signal.** Unlike integer [[DIV]], which kills the program with `SIGFPE` on division by zero, floating-point division by zero produces infinity and carries on (exceptions are masked in MXCSR by default). Test the divisor first if infinity is not acceptable, or check the sticky MXCSR.ZE flag afterwards.
- Division is the slowest basic operation: about 13–15 cycles latency for `divsd` on current CPUs (Zen 3, Skylake), with lower throughput than multiplication. In a loop dividing by the same value, multiply by the reciprocal instead, accepting the small difference shown above (exact only for powers of two).
- `divsd xmm0, xmm0` is `0/0 = NaN` when `xmm0` is 0, and 1.0 otherwise (except for inf and NaN).
- The VEX operand order: `vdivsd xmm0, xmm1, xmm2` is `xmm1 / xmm2`.

## See also
- [[MULSD]], [[SQRTSD]], [[ADDSD]], [[SUBSD]]
- [[Scalar Floating-Point Arithmetic]]
- [[SSE and SSE2 Overview#MXCSR - the SSE control and status register]]
