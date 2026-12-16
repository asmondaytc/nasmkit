---
tags: [instruction, group/sse-arithmetic]
aliases: [HADDPD, HSUBPS, HSUBPD, PHADDD, PHADDW, PHSUBD, PHSUBW]
---
# HADDPS

Horizontal add: add **neighbouring** lanes instead of matching lanes. `haddps xmm1, xmm2` gives `{a0+a1, a2+a3, b0+b1, b2+b3}` where `a` is `xmm1` and `b` is `xmm2`. `haddpd` does it for two doubles, `hsubps`/`hsubpd` subtract, and the integer forms `phaddd`, `phaddw` (and `phsub…`) came with SSSE3.

**Forms:** `haddps xmm1, xmm2/m128` · `haddpd`, `hsubps`, `hsubpd` alike · `phaddd`/`phaddw xmm1, xmm2/m128` · VEX: `vhaddps ymm1, ymm2, ymm3/m256` (within each 128-bit half) · **Extension:** SSE3 (`phadd…`: SSSE3; `ymm`: AVX, AVX2)

## Operation
```text
haddps xmm1, src:  {xmm1[0]+xmm1[1], xmm1[2]+xmm1[3], src[0]+src[1], src[2]+src[3]}
haddpd xmm1, src:  {xmm1[0]+xmm1[1], src[0]+src[1]}
hsubps:            {xmm1[0]-xmm1[1], ...}
phaddd:            as haddps, on int32 (wrapping)
```

## Flags
Not affected. MXCSR exception flags as for `addps`.

## Examples
```nasm
; haddps.asm - horizontal adds of neighbours
%include "fmt.inc"

section .data
align 16
a:   dd 1.0, 2.0, 3.0, 4.0
b:   dd 10.0, 20.0, 30.0, 40.0
d:   dd 1, 2, 3, 4

section .bss
alignb 16
out: resb 16

section .text
global _start
_start:
    movaps xmm0, [a]
    haddps xmm0, [b]                    ; {1+2, 3+4, 10+20, 30+40}
    cvttps2dq xmm0, xmm0                ; to int32 to print them
    movdqa [out], xmm0
    mov eax, [out]
    mov ebx, [out + 4]
    mov r12d, [out + 8]
    mov r13d, [out + 12]
    print "haddps: %d %d %d %d\n", rax, rbx, r12, r13

    movaps xmm0, [a]                    ; the sum of 4 floats in two steps
    haddps xmm0, xmm0                   ; {3, 7, 3, 7}
    haddps xmm0, xmm0                   ; {10, 10, 10, 10}
    cvtss2sd xmm0, xmm0
    movq rbx, xmm0
    print "sum of a: %.1f\n", rbx

    movdqa xmm1, [d]                    ; integers: phaddd (SSSE3)
    phaddd xmm1, xmm1                   ; {3, 7, 3, 7}
    phaddd xmm1, xmm1                   ; {10, ...}
    movd eax, xmm1
    print "phaddd sum: %d\n", rax
    sys_exit 0
```
```text
haddps: 3 7 30 70
sum of a: 10.0
phaddd sum: 10
```

## Notes
- **Usually not the fastest horizontal sum.** On most CPUs `haddps` is three or more micro-operations (shuffles and an add) and has a longer latency than `movhlps` + `addps` + `shufps` + `addss`. It saves bytes, not time. Inside a loop it is almost always the wrong tool; after a loop it hardly matters. See [[MOVHLPS]] and [[Packed Floating-Point Arithmetic#The horizontal sum idiom]].
- Where it fits: when the data is already laid out in pairs (complex numbers, `x, y` points), or to combine four registers of partial sums: `haddps a, b` + `haddps c, d` + `haddps` of those gives `{sum a, sum b, sum c, sum d}`.
- The 256-bit `vhaddps` works within each 128-bit half; combine the halves with `vextractf128` first ([[AVX and AVX2]]).

## See also
- [[ADDPS]], [[Packed Floating-Point Arithmetic]], [[MOVHLPS]], [[SHUFPS]]
