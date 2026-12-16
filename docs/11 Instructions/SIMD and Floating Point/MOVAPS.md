---
tags: [instruction, group/sse-move]
aliases: [MOVAPD]
---
# MOVAPS

Move 16 aligned bytes: load an `xmm` register from memory, store it, or copy one register to another. The memory address **must be a multiple of 16**, or the CPU raises a general-protection fault, which Linux reports as `SIGSEGV`. `movapd` is the same instruction for doubles (one byte longer, identical effect).

**Forms:** `movaps xmm, xmm/m128` · `movaps m128, xmm` · `movapd` (same forms) · VEX: `vmovaps xmm/ymm, xmm/ymm/m128/m256` and the store · **Extension:** SSE (`movapd`: SSE2; VEX: AVX)

## Operation
```text
if memory operand and (address mod 16) != 0:  #GP -> SIGSEGV
DEST[127:0] := SRC[127:0]
(VEX.256: 32 bytes, address must be a multiple of 32; VEX.128 zeroes bits 255:128)
```

## Flags
Not affected.

## Examples
```nasm
; misalign.asm - movaps on an address that is not a multiple of 16
%include "io.inc"

section .data
align 16
buf:    times 32 db 1

section .text
global _start
_start:
    movups xmm0, [buf + 4]          ; unaligned load: fine
    print_lit "movups [buf+4] ok", 10
    movaps xmm0, [buf + 4]          ; aligned load from buf+4: faults
    print_lit "not reached", 10
    sys_exit 0
```
```text
$ ./build/misalign; echo "exit status $?"
movups [buf+4] ok
Segmentation fault
exit status 139
```
gdb shows the faulting line:
```text
Program received signal SIGSEGV, Segmentation fault.
_start () at misalign.asm:13
13	    movaps xmm0, [buf + 4]          ; aligned load from buf+4: faults
```
The same happens with a legacy SSE arithmetic instruction (`addps xmm0, [buf + 4]`) and with `vmovaps` (VEX), but not with `vaddps xmm0, xmm0, [buf + 4]`: VEX arithmetic accepts unaligned memory. All three checked on this machine.

Register copies:
```nasm
    movaps xmm1, xmm0           ; copy all 128 bits (the usual way to copy a double, too)
    vmovaps ymm1, ymm0          ; AVX: 256 bits
```

## Notes
- **Align the data:** `align 16` before the label in `.data`/`.rodata`, `alignb 16` in `.bss` ([[Structures and Alignment]]). `align 32` for `ymm`.
- **Stack data:** `rsp` is 16-aligned only at the point of a `call` (before the push of the return address) in the System V ABI. Inside a function that has pushed an odd number of qwords, `[rsp]` is at 8 mod 16. C library functions use `movaps` on their stack, which is why calling `printf` with a misaligned stack crashes. See [[Stack Alignment]].
- A misaligned address is `SIGSEGV` with no "bad address" in the kernel message: the address is valid memory. In gdb, check `p/x $rsp` or the effective address modulo 16.
- `movaps` is the shortest encoding for a full register copy and is what compilers emit for `xmm` copies whatever the data type.
- When alignment is not guaranteed use [[MOVUPS]]; on current CPUs it is as fast as `movaps` when the address happens to be aligned.
- Integer code traditionally uses [[MOVDQA]]; the bits moved are the same.

## See also
- [[MOVUPS]], [[MOVDQA]], [[MOVDQU]]
- [[SSE and SSE2 Overview#Alignment]]
- [[SSE Data Movement]]
- [[Stack Alignment]]
