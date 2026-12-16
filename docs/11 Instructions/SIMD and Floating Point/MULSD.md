---
tags: [instruction, group/sse-arithmetic]
aliases: [MULSS]
---
# MULSD

Multiply scalar doubles: `xmm1 = xmm1 * src` in the low 64 bits. `mulss` does the same for floats.

**Forms:** `mulsd xmm1, xmm2/m64` · `mulss xmm1, xmm2/m32` · VEX: `vmulsd xmm1, xmm2, xmm3/m64` · `vmulss` · **Extension:** SSE2 (`mulss`: SSE; VEX: AVX)

## Operation
```text
mulsd:   xmm1[63:0] := round(xmm1[63:0] * src[63:0]);   xmm1[127:64] unchanged
mulss:   xmm1[31:0] := round(xmm1[31:0] * src[31:0]);   xmm1[127:32] unchanged
```

## Flags
No `rflags` bits change. MXCSR: IE (`0 * inf`), DE, OE (result too large), UE (too small), PE.

## Examples
```nasm
    ; area of a circle: pi * r * r   (r in xmm1)
    movsd xmm0, [pi]
    mulsd xmm0, xmm1
    mulsd xmm0, xmm1

    ; square in place
    mulsd xmm0, xmm0
```
[[Doubles and SSE Registers]] has the area calculation as a complete program printing `area of a circle with radius 2.50 = 19.6350`.

Overflow (checked in gdb):
```nasm
    movsd xmm1, [huge]          ; huge: dq 1e308
    mulsd xmm1, [ten]           ; ten: dq 10.0   ->  xmm1 = inf, MXCSR.OE and PE set
```

## Notes
- Multiplying by a power of two is exact (unless it overflows or becomes denormal).
- Multiplying by `0.1` is **not** the same as dividing by 10: `3.0 * 0.1 = 0.30000000000000004`, `3.0 / 10.0 = 0.29999999999999999` (the double nearest 0.3). See [[DIVSD]].
- Sign rules: the result's sign is the XOR of the operand signs, also for zeros and infinities: `-1.0 * 0.0 = -0.0`.
- Latency about 3 cycles on current CPUs, two per cycle. [[FMA Instructions]] combine a multiply and an add.

## See also
- [[ADDSD]], [[SUBSD]], [[DIVSD]], [[FMA Instructions]]
- [[Scalar Floating-Point Arithmetic]]
- [[ADDPS]] for `mulpd`/`mulps`
