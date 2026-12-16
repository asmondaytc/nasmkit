---
tags: [instruction, group/sse-arithmetic]
aliases: [SUBSS]
---
# SUBSD

Subtract scalar doubles: `xmm1 = xmm1 - src` in the low 64 bits. `subss` does the same for floats.

**Forms:** `subsd xmm1, xmm2/m64` · `subss xmm1, xmm2/m32` · VEX: `vsubsd xmm1, xmm2, xmm3/m64` (`xmm1 = xmm2 - xmm3`) · `vsubss` · **Extension:** SSE2 (`subss`: SSE; VEX: AVX)

## Operation
```text
subsd:   xmm1[63:0] := round(xmm1[63:0] - src[63:0]);   xmm1[127:64] unchanged
subss:   xmm1[31:0] := round(xmm1[31:0] - src[31:0]);   xmm1[127:32] unchanged
```

## Flags
No `rflags` bits change. MXCSR: IE (`inf - inf`), DE, OE, UE, PE.

## Examples
```nasm
    movsd xmm0, [a]
    subsd xmm0, [b]             ; xmm0 = a - b

    ; negation without a constant in memory: 0 - x
    xorpd xmm1, xmm1
    subsd xmm1, xmm0            ; xmm1 = -xmm0 (but 0 - (+0.0) = +0.0, not -0.0)
```

Cancellation (checked in gdb):
```nasm
; big: dq 1e16      one: dq 1.0
    movsd xmm0, [big]
    addsd xmm0, [one]           ; 1e16 + 1 rounds back to 1e16
    subsd xmm0, [big]           ; xmm0 = 0, not 1
```

## Notes
- Subtracting two nearly equal values loses relative precision ("catastrophic cancellation"): the leading digits cancel and the rounding errors of the inputs remain. Rearrange formulas to avoid it when possible.
- To negate exactly, including zero and NaN signs, flip the sign bit with `xorpd` ([[XORPS]]) rather than subtracting from zero.
- The operand order is the natural one (destination minus source). In the VEX form the first source is the minuend: `vsubsd xmm0, xmm1, xmm2` is `xmm1 - xmm2`.

## See also
- [[ADDSD]], [[MULSD]], [[DIVSD]], [[XORPS]]
- [[Scalar Floating-Point Arithmetic]]
