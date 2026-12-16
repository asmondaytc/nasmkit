---
tags: [instruction, group/sse-integer]
---
# PSADBW

Sum of absolute differences of unsigned bytes: for each group of 8 bytes, add up `|a - b|` and write the 16-bit total into the low word of that group's qword (the rest of the qword becomes 0). Made for video encoders (how different are two blocks of pixels?), it is also the fastest way to **add up bytes**: against a zero register, `|a - 0| = a`.

**Forms:** `psadbw xmm1, xmm2/m128` · VEX: `vpsadbw xmm1, xmm2, xmm3/m128`, `vpsadbw ymm1, ymm2, ymm3/m256` (AVX2: four sums) · **Extension:** SSE2 (SSE: `psadbw mm, mm/m64`)

## Operation
```text
psadbw xmm1, src:
  xmm1.qword[0] := sum(|xmm1.byte[i] - src.byte[i]|, i = 0..7)     (0 .. 2040)
  xmm1.qword[1] := sum(|xmm1.byte[i] - src.byte[i]|, i = 8..15)
(bytes are unsigned; the legacy memory operand must be 16-byte aligned)
```

## Flags
Not affected.

## Examples
```nasm
; psadbw.asm - sum of absolute differences; against zero: a sum of bytes
%include "fmt.inc"

section .data
align 16
a:    db 10, 20, 30, 40, 50, 60, 70, 80,   1, 2, 3, 4, 5, 6, 7, 255
b:    db 12, 18, 30, 45, 50, 50, 70, 90,   0, 0, 0, 0, 0, 0, 0, 0

section .text
global _start
_start:
    movdqa xmm0, [a]
    psadbw xmm0, [b]                    ; two 16-bit sums, one per 8 bytes
    movq rbx, xmm0                      ; low qword: |10-12| + |20-18| + ...
    pextrw r12d, xmm0, 4                ; the high qword's sum (word 4)
    print "low 8 bytes: %d, high 8 bytes: %d\n", rbx, r12

    ; sum of all 16 bytes of a: psadbw against zero, then add the halves
    movdqa xmm0, [a]
    pxor xmm1, xmm1
    psadbw xmm0, xmm1                   ; {sum of bytes 0-7, sum of bytes 8-15}
    pshufd xmm1, xmm0, 0x4E             ; swap the qwords
    paddq xmm0, xmm1
    movq rbx, xmm0
    print "sum of the 16 bytes: %d\n", rbx
    sys_exit 0
```
```text
low 8 bytes: 29, high 8 bytes: 283
sum of the 16 bytes: 643
```
The first `psadbw` compares two blocks: 2 + 2 + 0 + 5 + 0 + 10 + 0 + 10 = 29. The second adds the 16 bytes of `a` (360 + 283).

## Counting matches with psadbw
A compare gives `0xFF` (= −1) for each match. Subtracting the mask from a register of byte counters adds 1 per match, 16 counters at a time. Before a counter can pass 255, `psadbw` against zero adds the 16 counters into two qwords:
```nasm
.block:
    pxor xmm4, xmm4             ; 16 byte counters
    mov r8d, 255                ; at most 255 steps per block
.step:
    movdqa xmm0, [rdi + rcx]
    pcmpeqb xmm0, xmm1          ; -1 where equal to the byte in xmm1
    psubb xmm4, xmm0            ; counter + 1 there
    add rcx, 16
    dec r8d
    jnz .step                   ; (plus an end-of-buffer check)
    psadbw xmm4, xmm2           ; xmm2 = 0: two sums of 8 counters
    paddq xmm3, xmm4            ; running total in two qwords
```
This is `count_sse2` in `course/14-simd/speed.asm` ([[Lesson 14 - SIMD, Many Numbers at Once]]), about 25 times faster than a byte loop on this machine.

## Notes
- The sums are at most 8 × 255 = 2040, so they fit the 16 bits easily; the upper 48 bits of each qword are zeroed, which makes `paddq` on the result safe.
- To get the total of both halves: `pshufd xmm1, xmm0, 0x4E` + `paddq xmm0, xmm1` + `movq rax, xmm0`; or read the high sum with `pextrw eax, xmm0, 4`.
- Signed bytes: XOR them with `0x80` first (maps −128..127 to 0..255) and subtract 128 × the number of bytes afterwards.
- SSE4.1's `mpsadbw` computes eight sums of 4-byte groups at sliding offsets (block matching); it is a different tool.

## See also
- [[SSE Integer Instructions]], [[PCMPEQB]], [[PADDD]], [[PSHUFD]]
