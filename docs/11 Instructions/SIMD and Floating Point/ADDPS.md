---
tags: [instruction, group/sse-arithmetic]
aliases: [ADDPD, SUBPS, SUBPD, MULPS, MULPD, DIVPS, DIVPD]
---
# ADDPS

Packed floating-point arithmetic: add (`addps`/`addpd`), subtract (`subps`/`subpd`), multiply (`mulps`/`mulpd`) or divide (`divps`/`divpd`) every lane, four floats or two doubles per `xmm` register (eight or four per `ymm` with AVX). Each lane is computed exactly like the scalar instruction ([[ADDSD]]).

**Forms:** `addps xmm1, xmm2/m128` and the same for each mnemonic · VEX: `vaddps xmm1, xmm2, xmm3/m128` · `vaddps ymm1, ymm2, ymm3/m256` · **Extension:** SSE (`…pd`: SSE2; VEX: AVX)

## Operation
```text
addps: for i in 0..3:  xmm1.float[i]  := round(xmm1.float[i] + src.float[i])
addpd: for i in 0..1:  xmm1.double[i] := round(xmm1.double[i] + src.double[i])
(subtract, multiply, divide alike; legacy memory operand: 16-byte aligned)
```

## Flags
No `rflags` bits change. MXCSR flags are the OR over all lanes (IE, DE, ZE for divides, OE, UE, PE).

## Examples
```nasm
; a: dd 1.0, 2.0, 3.0, 4.0     b: dd 10.0, 20.0, 30.0, 40.0   (align 16)
    movaps xmm0, [a]
    addps xmm0, [b]             ; {11, 22, 33, 44}
    mulps xmm0, xmm0            ; {121, 484, 1089, 1936}
```

The dot-product loop from [[Packed Floating-Point Arithmetic#A complete loop - dot product]], 4 floats per iteration:
```nasm
.loop:
    movaps xmm1, [xs + rax*4]
    mulps xmm1, [ys + rax*4]
    addps xmm0, xmm1
    add eax, 4
    cmp eax, N
    jb .loop
```
It prints `dot = 99.00`.

Scaling an array of doubles by a constant:
```nasm
    movsd xmm1, [factor]
    unpcklpd xmm1, xmm1         ; {factor, factor}  (or movddup xmm1, [factor])
.scale:
    movupd xmm0, [rdi + rax*8]
    mulpd xmm0, xmm1
    movupd [rdi + rax*8], xmm0
    add rax, 2
    cmp rax, rcx
    jb .scale
```

## Notes
- **Alignment:** `addps xmm0, [mem]` faults on an address that is not a multiple of 16. Load with `movups` first, or use the VEX form (`vaddps xmm0, xmm0, [mem]`), which does not care.
- A loop leaves partial results in lanes; combine them once at the end ([[Packed Floating-Point Arithmetic#The horizontal sum idiom]]).
- Packed results can differ in the last bits from a sequential scalar loop because the additions happen in a different order.
- Arrays whose length is not a multiple of the lane count need a scalar loop (or a masked load, [[AVX and AVX2]]) for the remainder.
- Division is much slower than the others: about 10–15 cycles latency, and lower throughput.

## See also
- [[Packed Floating-Point Arithmetic]]
- [[ADDSD]], [[MULSD]], [[DIVSD]]
- [[SHUFPS]], [[XORPS]]
- [[AVX and AVX2]], [[FMA Instructions]]
