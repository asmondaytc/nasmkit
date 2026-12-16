---
tags: [instruction, group/sse-move]
aliases: [MOVD]
---
# MOVQ

Copy 64 bits (`movq`) or 32 bits (`movd`) between an `xmm` register and a general-purpose register or memory, without conversion. The rest of a destination `xmm` register is zeroed. This is how raw bits move between the integer and SIMD worlds, for example a double's bit pattern into `rax`.

**Forms:** `movq xmm, r64/m64` · `movq r64/m64, xmm` · `movq xmm, xmm` · `movd xmm, r32/m32` · `movd r32/m32, xmm` · VEX: `vmovq`, `vmovd` · **Extension:** SSE2 (VEX: AVX). (`movq`/`movd` with MMX registers also exist; obsolete.)

## Operation
```text
movq xmm1, r64/m64/xmm2:  xmm1[63:0] := SRC[63:0];  xmm1[127:64] := 0
movq r64/m64, xmm1:       DEST := xmm1[63:0]
movd xmm1, r32/m32:       xmm1[31:0] := SRC;         xmm1[127:32] := 0
movd r32/m32, xmm1:       DEST := xmm1[31:0]   (a 32-bit register write zeroes bits 63:32 of the r64)
```

## Flags
Not affected.

## Examples
```nasm
    mov rax, __?float64?__(2.5)     ; the IEEE bit pattern of 2.5 as an integer
    movq xmm1, rax                  ; xmm1 = 2.5 (and 0.0 in the upper lane)

    movq rbx, xmm0                  ; save a double's bits in a callee-saved register
    ccall puts, msg                 ; (C destroys all xmm registers)
    movq xmm0, rbx                  ; restore it

    mov rax, -1
    movq xmm4, rax                  ; xmm4 = {0xffffffffffffffff, 0}
    mov eax, 7
    movd xmm5, eax                  ; xmm5 = {7, 0, 0, 0} as dwords: bits 127:32 cleared
    movapd xmm2, [pair]             ; {1.0, 2.0}
    movq xmm3, xmm2                 ; {1.0, 0.0}: low qword copied, high zeroed
```
Checked in gdb with `p/x $xmm4.v2_int64`, `p/x $xmm5.v4_int32`, `p $xmm3.v2_double`.

Testing the sign of a double (true also for −0.0):
```nasm
    movq rax, xmm0
    test rax, rax
    js .negative
```

## Notes
- **Bits, not values.** `movq xmm0, rax` with `rax = 3` gives the tiny denormal whose bit pattern is 3, not 3.0. To convert an integer use [[CVTSI2SD]].
- `movq xmm1, xmm2` is not a full copy: it zeroes the high half. It is the idiom for "clear the upper lane".
- The size follows the mnemonic: `movd xmm0, rax` is an error in NASM 3.01 ("invalid combination of opcode and operands"); write `movq` for 64-bit registers and `movd` with 32-bit ones (`movd xmm0, eax`).
- `mov` cannot name an `xmm` register; `movq`/`movd` (and `pinsrq`/`pextrq`) are the bridges.
- For the upper qword use `pextrq rax, xmm0, 1` / `pinsrq xmm0, rax, 1` (SSE4.1), or `movhlps` + `movq`.
- On most current CPUs moving between general and vector registers costs a few cycles of latency; keep values in one domain inside loops.

## See also
- [[MOVSD]], [[CVTSI2SD]], [[CVTTSD2SI]]
- [[SSE Data Movement#Moving between general and xmm registers]]
- [[Doubles and SSE Registers#Double constants]]
- [[MOV]]
