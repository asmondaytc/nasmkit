---
tags: [instruction, simd, floating-point, family]
---
# Packed Floating-Point Arithmetic

Packed instructions apply one operation to every lane of a register at once: four `float`s (`…ps`) or two `double`s (`…pd`) in an `xmm` register, eight or four in a `ymm` register with AVX. A loop over an array processes 4 (or 8) elements per iteration instead of one. Each lane is computed exactly as the scalar instruction would compute it.

## The instructions

| Instruction | Operands | Does (per lane) | Ext. |
|---|---|---|---|
| `addps` / `addpd` | `xmm, xmm/m128` | `a + b` | SSE / SSE2 · [[ADDPS]] |
| `subps` / `subpd` | `xmm, xmm/m128` | `a - b` | [[ADDPS]] |
| `mulps` / `mulpd` | `xmm, xmm/m128` | `a * b` | [[ADDPS]] |
| `divps` / `divpd` | `xmm, xmm/m128` | `a / b` | [[ADDPS]] |
| `sqrtps` / `sqrtpd` | `xmm, xmm/m128` | `sqrt(b)` | SSE / SSE2 |
| `minps`, `maxps`, `minpd`, `maxpd` | `xmm, xmm/m128` | minimum / maximum (NaN rules as [[MINSD]]) | SSE / SSE2 |
| `rcpps` | `xmm, xmm/m128` | approximate `1/b`, relative error ≤ 1.5·2⁻¹² | SSE |
| `rsqrtps` | `xmm, xmm/m128` | approximate `1/sqrt(b)`, same accuracy | SSE |
| `andps`, `andnps`, `orps`, `xorps` (`…pd`) | `xmm, xmm/m128` | bitwise logic | SSE / SSE2 · [[XORPS]] |
| `haddps` / `haddpd` | `xmm, xmm/m128` | add adjacent pairs: `{a0+a1, a2+a3, b0+b1, b2+b3}` | SSE3 · [[HADDPS]] |
| `hsubps` / `hsubpd` | `xmm, xmm/m128` | subtract adjacent pairs | SSE3 |
| `addsubps` / `addsubpd` | `xmm, xmm/m128` | even lanes subtract, odd lanes add | SSE3 |
| `dpps` / `dppd` | `xmm, xmm/m128, imm8` | dot product; imm8 selects inputs and outputs | SSE4.1 |
| `blendps` / `blendpd` | `xmm, xmm/m128, imm8` | per lane: imm8 bit set → take source | SSE4.1 |
| `blendvps` / `blendvpd` | `xmm, xmm/m128, xmm0` | per lane: sign bit of `xmm0` set → take source | SSE4.1 |
| `roundps` / `roundpd` | `xmm, xmm/m128, imm8` | round each lane ([[ROUNDSD]]) | SSE4.1 |
| `cmpps` / `cmppd` | `xmm, xmm/m128, imm8` | compare → mask ([[Floating-Point Comparisons]]) | SSE / SSE2 |
| `vfmadd…ps` / `…pd` | `xmm/ymm` × 3 | `a*b + c`, one rounding ([[FMA Instructions]]) | FMA |
| `vaddps ymm…`, etc. | `ymm, ymm, ymm/m256` | the same on 8 floats / 4 doubles | AVX ([[AVX and AVX2]]) |

Shuffles (`shufps`, `unpcklps`), which move lanes around, are in [[Shuffles and Unpacks]]. Conversions (`cvtps2pd`) in [[Conversion Instructions]].

## Lane by lane

```nasm
; a: dd 1.0, 2.0, 3.0, 4.0     b: dd 10.0, 20.0, 30.0, 40.0     (16-byte aligned)
    movaps xmm0, [a]
    addps xmm0, [b]             ; {11, 22, 33, 44}
    movaps xmm1, [a]
    haddps xmm1, [b]            ; {3, 7, 30, 70}      pairs added
    movaps xmm2, [a]
    addsubps xmm2, [b]          ; {-9, 22, -27, 44}   sub, add, sub, add
    movaps xmm3, [a]
    dpps xmm3, [b], 0xF1        ; {300, 0, 0, 0}      1*10+2*20+3*30+4*40 into lane 0
```

The `dpps` immediate: the high 4 bits choose which lane products are summed (F = all four), the low 4 bits which result lanes receive the sum (1 = lane 0 only; the others get 0.0).

The memory operands of the legacy (non-`v`) packed instructions must be 16-byte aligned, or the CPU faults ([[SSE and SSE2 Overview#Alignment]]). The VEX forms (`vaddps xmm0, xmm0, [b]`) accept any address.

## A complete loop - dot product

```nasm
; dot.asm - dot product of two float arrays, four lanes at a time
%include "ccall.inc"
extern printf

N equ 12                            ; a multiple of 4

section .rodata
align 16
xs:     dd 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0
ys:     dd 0.5, 0.5, 0.5, 0.5, 2.0, 2.0, 2.0, 2.0, 1.0, 1.0, 1.0, 1.0
cstr fmt, "dot = %.2f", 10

section .text
global main
cfunc main
    xorps xmm0, xmm0                ; four running sums
    xor eax, eax
.loop:
    movaps xmm1, [xs + rax*4]       ; 4 floats from xs
    mulps xmm1, [ys + rax*4]        ; times 4 floats from ys
    addps xmm0, xmm1                ; add to the 4 sums
    add eax, 4
    cmp eax, N
    jb .loop

    ; horizontal sum: add the four lanes of xmm0 together
    movhlps xmm1, xmm0              ; xmm1 = {s2, s3, s2, s3}
    addps xmm0, xmm1                ; lane0 = s0+s2, lane1 = s1+s3
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55         ; xmm1 = lane 1 in every lane
    addss xmm0, xmm1                ; lane0 = s0+s1+s2+s3

    cvtss2sd xmm0, xmm0             ; printf wants a double
    ccallf printf, {fmt}, {xmm0}
    xor eax, eax
cret
```
```text
dot = 99.00
```

(1+2+3+4)·0.5 + (5+6+7+8)·2 + (9+10+11+12)·1 = 5 + 52 + 42 = 99.

### The horizontal sum idiom

Packed loops leave partial results spread across lanes. Adding the lanes of one register together is a "horizontal" operation, which SIMD hardware is not built for. The fastest portable sequence halves the width twice:

```nasm
    ; four floats in xmm0 -> their sum in lane 0
    movhlps xmm1, xmm0          ; xmm1 = {s2, s3, s2, s3}  (high half to low)
    addps xmm0, xmm1            ; {s0+s2, s1+s3, ...}
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55     ; lane 1 everywhere
    addss xmm0, xmm1            ; s0+s1+s2+s3 in lane 0

    ; two doubles in xmm0 -> their sum in lane 0
    movhlps xmm1, xmm0          ; (or: unpckhpd xmm1, xmm0 after movapd xmm1, xmm0)
    addsd xmm0, xmm1
```

`haddps xmm0, xmm0` twice also works and is shorter, but `haddps` decodes into 3 or more micro-operations on most CPUs and is usually slower than the shuffle-and-add sequence. Do the horizontal sum once, after the loop, never inside it. For a `ymm` register first add the two 128-bit halves (`vextractf128 xmm1, ymm0, 1` + `vaddps xmm0, xmm0, xmm1`), as [[AVX and AVX2]] shows.

Note that summing in four lanes changes the order of the additions, so the result can differ from a sequential sum in the last bits. Compilers do not vectorize floating-point reductions unless allowed to reorder (`-ffast-math`); in assembly you decide.

## Absolute value, negation and select without branches

Floating-point sign manipulation is bit logic on the sign bit:

```nasm
; absmask: dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
; neg:     dd -1.5, 2.5, -3.5, 4.5
    movaps xmm4, [neg]
    andps xmm4, [absmask]       ; {1.5, 2.5, 3.5, 4.5}   fabs on all lanes
```

`xorps` with `0x80000000` in each lane negates; `andnps` with the same mask is `fabs` too. See [[XORPS]].

A mask from `cmpps` selects lanes. `blendvps` takes the mask in `xmm0` implicitly:

```nasm
; a = {1, 2, 3, 4}, b = {10, 20, 30, 40}, c = {4, 2, 3, 1}
    movaps xmm0, [a]
    cmpltps xmm0, [c]           ; a < c ?  {all ones, 0, 0, 0}
    movaps xmm5, [a]
    blendvps xmm5, [b], xmm0    ; {10, 2, 3, 4}: b where the mask is set
```

## Approximations - rcpps and rsqrtps

`rcpps` and `rsqrtps` return about 12 correct bits, much faster than `divps`/`sqrtps` on older CPUs:

```nasm
; c: dd 4.0, 2.0, 3.0, 1.0
    rcpps xmm8, [c]             ; {0.249938965, 0.49987793, 0.333312988, 0.999755859}
    sqrtps xmm9, [c]            ; {2, 1.41421354, 1.73205078, 1}
```

They are for graphics and games where 12 bits is enough, or as the starting point of a Newton-Raphson step (`x1 = x0·(2 − b·x0)` doubles the correct bits). The exact results differ between CPU vendors: do not use them where results must be reproducible. There are no double-precision versions before AVX-512.

## See also
- [[ADDPS]], [[XORPS]], [[SHUFPS]], [[MINSD]]
- [[Scalar Floating-Point Arithmetic]]: special values and precision apply to every lane
- [[Shuffles and Unpacks]], [[AVX and AVX2]], [[FMA Instructions]]
- [[SSE and SSE2 Overview]]
