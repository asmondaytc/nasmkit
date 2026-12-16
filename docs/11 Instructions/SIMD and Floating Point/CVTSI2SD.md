---
tags: [instruction, group/sse-conversion]
aliases: [CVTSI2SS]
---
# CVTSI2SD

Convert a signed integer (32 or 64 bits, from a general register or memory) to a double in the low lane of an `xmm` register. `cvtsi2ss` converts to a float. This is C's `(double)n`.

**Forms:** `cvtsi2sd xmm, r/m32` · `cvtsi2sd xmm, r/m64` · `cvtsi2ss xmm, r/m32` · `cvtsi2ss xmm, r/m64` · VEX: `vcvtsi2sd xmm1, xmm2, r/m32/64` · **Extension:** SSE2 (`cvtsi2ss`: SSE; VEX: AVX)

## Operation
```text
cvtsi2sd xmm1, r/m:  xmm1[63:0] := ConvertToDouble(SignedInteger(src))   rounded per MXCSR.RC
                     xmm1[127:64] unchanged
cvtsi2ss:            xmm1[31:0] := ConvertToFloat(...); xmm1[127:32] unchanged
```
A 32-bit integer always converts exactly to a double. A 64-bit integer is exact up to 2⁵³ in magnitude; beyond that it is rounded. For floats, exact up to 2²⁴.

## Flags
No `rflags` bits change. MXCSR.PE (inexact) when rounding happened.

## Examples
```nasm
    mov rax, 1000
    cvtsi2sd xmm2, rax          ; xmm2 = 1000.0

    cvtsi2sd xmm0, qword [n]    ; from memory: WRITE THE SIZE
    cvtsi2sd xmm1, ecx          ; a 32-bit int
```

Checked in gdb with `n: dq 4294967296` (2³²):
```nasm
    cvtsi2sd xmm2, [n]          ; xmm2 = 0.0 !  NASM chose dword: the low 32 bits are 0
    cvtsi2sd xmm3, qword [n]    ; xmm3 = 4294967296.0
```
NASM 3.01 assembles `cvtsi2sd xmm, [mem]` as the 32-bit form without a warning. objdump shows `cvtsi2sd xmm11, DWORD PTR [rip+…]`. Always write `qword` or `dword`.

Precision limit (complete program in [[Conversion Instructions]]):
```nasm
    mov rax, (1 << 53) + 1
    cvtsi2sd xmm0, rax          ; 9007199254740992.0: the +1 is lost
```

## Notes
- **Signed only.** An unsigned 64-bit value with the top bit set converts as a negative number. [[Conversion Instructions#Unsigned 64-bit integers]] shows the fix; for unsigned 32-bit values, zero-extend into a 64-bit register and use the 64-bit form.
- The destination's upper bits are kept, so the instruction depends on the old value of the register: a loop doing `cvtsi2sd xmm0, rax` waits for the previous `xmm0`. Compilers break the dependency with `pxor xmm0, xmm0` (or `vxorps`) first.
- There is no form taking an `xmm` integer: for integers already in an `xmm` register use `cvtdq2pd` (packed int32 → double).
- The reverse is [[CVTTSD2SI]].

## See also
- [[CVTTSD2SI]], [[CVTSD2SS]]
- [[Conversion Instructions]]
- [[Doubles and SSE Registers]]
