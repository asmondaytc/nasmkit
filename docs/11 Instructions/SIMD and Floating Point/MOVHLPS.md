---
tags: [instruction, group/sse-move]
aliases: [MOVLHPS]
---
# MOVHLPS

Move the high two floats of one register into the low two of another (`movhlps`), or the low two into the high two (`movlhps`). The other half of the destination is kept. `movhlps` is the first step of a horizontal sum: it brings lanes 2 and 3 under lanes 0 and 1, so one `addps` adds them.

**Forms:** `movhlps xmm1, xmm2` · `movlhps xmm1, xmm2` (registers only) · VEX: `vmovhlps xmm1, xmm2, xmm3`, `vmovlhps xmm1, xmm2, xmm3` · **Extension:** SSE

## Operation
```text
movhlps xmm1, xmm2:  xmm1[63:0]   := xmm2[127:64];  xmm1[127:64] unchanged
movlhps xmm1, xmm2:  xmm1[127:64] := xmm2[63:0];    xmm1[63:0]   unchanged
vmovhlps xmm1, xmm2, xmm3:  xmm1[63:0] := xmm3[127:64]; xmm1[127:64] := xmm2[127:64]; bits above 127 := 0
```

## Flags
Not affected.

## Examples
```nasm
; movhlps.asm - the horizontal sum of four floats
%include "fmt.inc"

section .data
align 16
v:    dd 1.5, 2.25, 4.0, 8.125

section .text
global _start
_start:
    movaps xmm0, [v]                    ; {1.5, 2.25, 4.0, 8.125}
    movhlps xmm1, xmm0                  ; xmm1 low = {4.0, 8.125}
    addps xmm0, xmm1                    ; low two: {5.5, 10.375}
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55             ; lane 1 everywhere
    addss xmm0, xmm1                    ; lane 0 = 15.875
    cvtss2sd xmm0, xmm0
    movq rbx, xmm0
    print "sum = %.3f\n", rbx

    movaps xmm2, [v]
    xorps xmm3, xmm3
    movlhps xmm3, xmm2                  ; xmm3 = {0, 0, 1.5, 2.25}
    shufps xmm3, xmm3, 0xFE             ; lane 0 = lane 2 = 1.5
    cvtss2sd xmm3, xmm3
    movq rbx, xmm3
    print "movlhps put lane 0 into lane 2: %.2f\n", rbx
    sys_exit 0
```
```text
sum = 15.875
movlhps put lane 0 into lane 2: 1.50
```

## Notes
- The memory forms are separate instructions: `movhps`/`movlps` load or store 8 bytes into the high or low half (`movhps xmm0, [mem]`, `movlps [mem], xmm0`).
- For doubles, `unpckhpd xmm1, xmm1` (after copying) or `movhlps` both bring the high double down; `movhlps` works on any 64 bits.
- The full horizontal sum of four floats: `movhlps`, `addps`, `shufps … 0x55`, `addss` (4 instructions, each fast); see [[Packed Floating-Point Arithmetic#The horizontal sum idiom]]. With `haddps` it is two instructions but usually slower ([[HADDPS]]).

## See also
- [[SHUFPS]], [[Shuffles and Unpacks]], [[MOVAPS]]
- [[ADDPS]], [[HADDPS]]
