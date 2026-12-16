---
tags: [instruction, group/sse-integer]
aliases: [PMINSD, PMAXUB, PMINUB, PMAXSW, PMINSW, PMAXSB, PMINSB, PMAXUW, PMINUW, PMAXUD, PMINUD]
---
# PMAXSD

Packed integer maximum (`pmax…`) and minimum (`pmin…`), lane by lane. The letters after `pmax` say the type: `ub` unsigned bytes, `sw` signed words, `sd` signed dwords, and so on. SSE2 has only `pmaxub`/`pminub` and `pmaxsw`/`pminsw`; SSE4.1 added the other six combinations.

**Forms:** `pmaxsd xmm1, xmm2/m128` and the same for each mnemonic · VEX: `vpmaxsd xmm1, xmm2, xmm3/m128`, `ymm` with AVX2 · **Extension:** SSE2 (`pmaxub`, `pminub`, `pmaxsw`, `pminsw`), SSE4.1 (`pmaxsb`, `pminsb`, `pmaxuw`, `pminuw`, `pmaxsd`, `pminsd`, `pmaxud`, `pminud`)

## Operation
```text
pmaxsd: for i in 0..3:   xmm1.dword[i] := max_signed(xmm1.dword[i], src.dword[i])
pminub: for i in 0..15:  xmm1.byte[i]  := min_unsigned(xmm1.byte[i], src.byte[i])
(the other forms alike; legacy memory operand: 16-byte aligned)
```

## Flags
Not affected.

## Examples
```nasm
; pmaxsd.asm - lane-by-lane minimum and maximum
%include "simd.inc"
%include "fmt.inc"

section .data
align 16
a:   dd 5, -3, 100, -2147483648
b:   dd 7, -9, 100, 1
ub:  db 200, 10, 255, 0, 128, 127, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
vb:  db 100, 20, 254, 1, 127, 128, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10

section .bss
alignb 16
out: resb 16
out2: resb 16

section .text
global _start
_start:
    movdqa xmm0, [ub]
    pmaxub xmm0, [vb]                   ; SSE2: unsigned bytes
    movdqa [out], xmm0
    movzx eax, byte [out]
    movzx ebx, byte [out + 4]
    movzx r12d, byte [out + 5]
    print "pmaxub: %d %d %d (unsigned: 200 > 100, 128 > 127)\n", rax, rbx, r12

    cpu_require CPU_SSE41
    movdqa xmm0, [a]
    movdqa xmm1, xmm0
    pmaxsd xmm0, [b]                    ; SSE4.1: signed dwords
    pminsd xmm1, [b]
    movdqa [out2], xmm1                 ; keep it: print may change xmm registers
    movdqa [out], xmm0
    movsxd rax, dword [out]
    movsxd rbx, dword [out + 4]
    movsxd r12, dword [out + 8]
    movsxd r13, dword [out + 12]
    print "pmaxsd: %d %d %d %d\n", rax, rbx, r12, r13
    movsxd rax, dword [out2]
    movsxd rbx, dword [out2 + 4]
    movsxd r12, dword [out2 + 8]
    movsxd r13, dword [out2 + 12]
    print "pminsd: %d %d %d %d\n", rax, rbx, r12, r13
    sys_exit 0
```
```text
pmaxub: 200 128 128 (unsigned: 200 > 100, 128 > 127)
pmaxsd: 7 -3 100 1
pminsd: 5 -9 100 -2147483648
```
`pmaxub` treats 128 as larger than 127 (unsigned); `pmaxsd` treats `0x80000000` as the smallest dword (signed).

## Without SSE4.1
A signed dword maximum from SSE2 instructions, `xmm0 = max(xmm0, xmm1)`:
```nasm
    movdqa xmm2, xmm1
    pcmpgtd xmm2, xmm0          ; -1 where xmm1 > xmm0
    pand xmm1, xmm2             ; xmm1 there
    pandn xmm2, xmm0            ; xmm0 elsewhere (pandn = ~mask & src)
    por xmm2, xmm1
    movdqa xmm0, xmm2
```
`course/14-simd/sol2_max.asm` uses both and checks [[cpu_has]] `CPU_SSE41` before `pmaxsd`.

## Notes
- **Tests with `pminub`.** `pminub` + [[PCMPEQB]] is an unsigned compare: `a <= b` exactly where `min(a, b) == a`. glibc's string functions use `pminub` to combine several blocks before one zero test: the minimum of two blocks has a 0 byte if either has one.
- The maximum of a whole array: keep a running maximum per lane, then reduce the four lanes with two [[PSHUFD]] + `pmaxsd` steps, like a horizontal sum.
- Floating point has its own: `maxps`, `minpd` (see [[MINSD]] for the NaN rules).

## See also
- [[SSE Integer Instructions]], [[PCMPEQB]], [[PXOR]] (`pand`, `pandn`, `por`)
- [[Lesson 14 - SIMD, Many Numbers at Once]]
