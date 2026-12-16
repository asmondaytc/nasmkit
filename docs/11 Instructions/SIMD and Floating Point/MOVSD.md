---
tags: [instruction, group/sse-move]
---
# MOVSD

Move a scalar double (64 bits): load it from memory into the low half of an `xmm` register, store it, or copy it between registers. This is the SSE2 instruction; the string instruction with the same name is described below.

**Forms:** `movsd xmm, m64` · `movsd m64, xmm` · `movsd xmm, xmm` · VEX: `vmovsd xmm, m64` · `vmovsd m64, xmm` · `vmovsd xmm1, xmm2, xmm3` · **Extension:** SSE2 (VEX: AVX)

## Operation
```text
movsd xmm1, m64:     xmm1[63:0] := m64;        xmm1[127:64] := 0      (load ZEROES the upper half)
movsd m64, xmm1:     m64 := xmm1[63:0]
movsd xmm1, xmm2:    xmm1[63:0] := xmm2[63:0]; xmm1[127:64] unchanged (register copy MERGES)
vmovsd xmm1, m64:            xmm1[63:0] := m64;  bits 255:64 := 0
vmovsd xmm1, xmm2, xmm3:     xmm1[63:0] := xmm3[63:0]; xmm1[127:64] := xmm2[127:64]; bits 255:128 := 0
```
Legacy forms leave bits 255:128 of the `ymm` register unchanged.

## Flags
Not affected.

## Examples
```nasm
; movsd.asm - the two behaviours of movsd
%include "syscalls.inc"
section .rodata
align 16
four:   dq 1.0, 2.0
x:      dq 9.0
section .text
global _start
_start:
    movapd xmm0, [four]         ; xmm0 = {1.0, 2.0}
    movapd xmm1, [four]
    mov rax, __?float64?__(5.0)
    movq xmm2, rax              ; xmm2 = {5.0, 0.0}
    movsd xmm0, xmm2            ; reg-reg: low replaced, high kept
here1:
    movsd xmm1, [x]             ; load: low = 9.0, high zeroed
here2:
    movss xmm3, [four]          ; low dword of 1.0's bit pattern
    sys_exit 0
```
Checked in gdb:
```text
(gdb) break here1
(gdb) run
(gdb) p $xmm0.v2_double
$1 = {5, 2}            <- movsd xmm0, xmm2: low lane replaced, the 2.0 above it kept
(gdb) continue
(gdb) p $xmm1.v2_double
$2 = {9, 0}            <- movsd xmm1, [x]: the 2.0 above it was zeroed
```

Typical uses:
```nasm
    movsd xmm0, [x]         ; load a double
    movsd [y], xmm0         ; store it
    movsd xmm0, [rbx + 8*rcx]   ; element rcx of an array of doubles
```

## Notes
- **Two behaviours.** A load from memory zeroes bits 127:64; a register-to-register copy keeps them. Scalar code only uses the low lane, so usually it does not matter; code that later uses the whole register (`movapd`, packed arithmetic, `unpcklpd`) sees the difference.
- **Copying a double between registers:** `movapd xmm1, xmm0` (or `movaps`) is preferred over `movsd xmm1, xmm0`. The full copy does not depend on the old value of `xmm1`, and modern CPUs perform it at register-rename time with no latency. The `movsd` merge has to wait for `xmm1`.
- No alignment requirement: the memory operand is 8 bytes at any address.
- **The name clash.** `movsd` is also the string instruction "move string doubleword" (`[rdi] := dword [rsi]`, advance both), the 32-bit member of [[MOVS]]. NASM decides by the operands: `movsd` alone (or `rep movsd`) is the string instruction, encoded `a5`; `movsd xmm0, [x]` is the SSE2 move, encoded `f2 0f 10 …`. Disassemblers show the string form as `movs dword [rdi], dword [rsi]`. [[CMPS|CMPSD]] has the same clash with the SSE2 compare (see [[Floating-Point Comparisons#The cmpsd name clash]]).
- For a `float` use [[MOVSS]]; for 64 bits of integer data, [[MOVQ]] (which zeroes the upper half in every form).
- To load a double constant there is no immediate form: keep the constant in memory or use `mov rax, __?float64?__(2.5)` + `movq xmm0, rax`. See [[Doubles and SSE Registers#Double constants]].
- [[ccallf]] uses `movsd` to move double arguments between the stack and `xmm0`–`xmm7`.

## See also
- [[MOVSS]], [[MOVQ]], [[MOVAPS]]
- [[SSE Data Movement]]
- [[MOVS]]: the string instruction
- [[Doubles and SSE Registers]]
