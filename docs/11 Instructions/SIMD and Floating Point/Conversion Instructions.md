---
tags: [instruction, simd, floating-point, family]
---
# Conversion Instructions

Instructions that convert between integers, `double`, `float` and half precision. The names read as "convert *from* 2 *to*": `cvtsi2sd` is "signed integer to scalar double". An extra `t` (`cvttsd2si`) means **truncate** toward zero, like a C cast; without it the conversion rounds using the MXCSR rounding mode (round to nearest, ties to even, by default).

## The instructions

Scalar:

| Instruction | Operands | Does | Ext. | Note |
|---|---|---|---|---|
| `cvtsi2sd` | `xmm, r/m32` or `r/m64` | signed integer → double | SSE2 | [[CVTSI2SD]] |
| `cvtsi2ss` | `xmm, r/m32` or `r/m64` | signed integer → float | SSE | [[CVTSI2SD]] |
| `cvttsd2si` | `r32/r64, xmm/m64` | double → signed integer, truncating | SSE2 | [[CVTTSD2SI]] |
| `cvtsd2si` | `r32/r64, xmm/m64` | double → signed integer, MXCSR rounding | SSE2 | [[CVTTSD2SI]] |
| `cvttss2si`, `cvtss2si` | `r32/r64, xmm/m32` | float → signed integer | SSE | [[CVTTSD2SI]] |
| `cvtsd2ss` | `xmm, xmm/m64` | double → float (rounds) | SSE2 | [[CVTSD2SS]] |
| `cvtss2sd` | `xmm, xmm/m32` | float → double (exact) | SSE2 | [[CVTSD2SS]] |
| `roundsd`, `roundss` | `xmm, xmm/m, imm8` | round to an integral value, stay floating point | SSE4.1 | [[ROUNDSD]] |

Packed:

| Instruction | Operands | Does | Ext. |
|---|---|---|---|
| `cvtdq2ps` | `xmm, xmm/m128` | 4 int32 → 4 float | SSE2 |
| `cvtps2dq`, `cvttps2dq` | `xmm, xmm/m128` | 4 float → 4 int32 (round / truncate) | SSE2 |
| `cvtdq2pd` | `xmm, xmm/m64` | low 2 int32 → 2 double | SSE2 |
| `cvtpd2dq`, `cvttpd2dq` | `xmm, xmm/m128` | 2 double → 2 int32 in the low half, upper half zeroed | SSE2 |
| `cvtps2pd` | `xmm, xmm/m64` | low 2 float → 2 double | SSE2 |
| `cvtpd2ps` | `xmm, xmm/m128` | 2 double → 2 float in the low half, upper half zeroed | SSE2 |
| `roundps`, `roundpd` | `xmm, xmm/m128, imm8` | round every lane | SSE4.1 |
| `vcvtph2ps` | `xmm/ymm, xmm/m64/m128` | 4 or 8 half-precision (16-bit) → float | F16C |
| `vcvtps2ph` | `xmm/m64/m128, xmm/ymm, imm8` | float → half, imm8 = rounding mode | F16C |
| `cvtpi2ps`, `cvtps2pi`, `cvtpi2pd`… | MMX operands | old MMX forms; avoid | SSE |

With AVX (`v` prefix) the packed conversions also work on `ymm`: `vcvtdq2pd ymm0, xmm1` turns 4 ints into 4 doubles. AVX-512 adds unsigned and 64-bit-integer conversions (`vcvtusi2sd`, `vcvtqq2pd`, `vcvttpd2uqq`); they are not available here ([[AVX-512 Overview]]).

There is no instruction for unsigned 64-bit integers before AVX-512; the [[#Unsigned 64-bit integers]] section shows the standard workarounds.

## Truncation, rounding and out-of-range values

```nasm
; conv.asm - double <-> integer conversions and their edge cases
%include "ccall.inc"
extern printf

section .rodata
cstr fmt_r, "%-6g  cvttsd2si=%3ld  cvtsd2si=%3ld", 10
cstr fmt_big, "%-6s  cvttsd2si -> 0x%016lx   32-bit: 0x%08x", 10
cstr fmt_53, "cvtsi2sd(2^53 + 1) = %.1f", 10
cstr fmt_f, "0.1 as double = %.20f", 10
cstr fmt_s, "0.1 as float  = %.20f", 10
cstr s_big, "1e19"
cstr s_nan, "NaN"
vals:   dq 2.5, -2.5, 2.7, -2.7, 3.5
nvals   equ ($ - vals) / 8
big:    dq 1e19
nan:    dq __?QNaN?__
tenth:  dq 0.1

section .bss
tmp:    resq 1

section .text
global main
cfunc main
    xor r12d, r12d
.loop:
    movsd xmm0, [vals + r12*8]
    cvttsd2si r13, xmm0             ; truncate toward zero
    cvtsd2si r14, xmm0              ; round with MXCSR mode (nearest-even)
    ccallf printf, {fmt_r, r13, r14}, {qword [vals + r12*8]}
    inc r12
    cmp r12, nvals
    jb .loop

    ; out of range and NaN give the "integer indefinite" value
    cvttsd2si r13, [big]
    cvttsd2si r14d, [big]
    ccall printf, fmt_big, s_big, r13, r14
    cvttsd2si r13, [nan]
    cvttsd2si r14d, [nan]
    ccall printf, fmt_big, s_nan, r13, r14

    ; a double has 53 significant bits
    mov rax, (1 << 53) + 1
    cvtsi2sd xmm0, rax
    ccallf printf, {fmt_53}, {xmm0}

    ; float has 24 bits: round trip through cvtsd2ss / cvtss2sd
    ccallf printf, {fmt_f}, {qword [tenth]}
    cvtsd2ss xmm0, [tenth]          ; double -> float
    cvtss2sd xmm0, xmm0             ; float -> double (exact)
    ccallf printf, {fmt_s}, {xmm0}
    xor eax, eax
cret
```
```text
2.5     cvttsd2si=  2  cvtsd2si=  2
-2.5    cvttsd2si= -2  cvtsd2si= -2
2.7     cvttsd2si=  2  cvtsd2si=  3
-2.7    cvttsd2si= -2  cvtsd2si= -3
3.5     cvttsd2si=  3  cvtsd2si=  4
1e19    cvttsd2si -> 0x8000000000000000   32-bit: 0x80000000
NaN     cvttsd2si -> 0x8000000000000000   32-bit: 0x80000000
cvtsi2sd(2^53 + 1) = 9007199254740992.0
0.1 as double = 0.10000000000000000555
0.1 as float  = 0.10000000149011611938
```

What it shows:

- `cvttsd2si` truncates toward zero: 2.7 → 2, −2.7 → −2. This is C's `(long)x`.
- `cvtsd2si` rounds to nearest, **ties to even**: 2.5 → 2, 3.5 → 4, −2.5 → −2. This is C's `lrint(x)`, not `lround` (which rounds ties away from zero). Change the mode via MXCSR ([[SSE and SSE2 Overview#MXCSR - the SSE control and status register]]) or round first with [[ROUNDSD]].
- When the result does not fit (1e19 > 2⁶³) or the input is NaN or infinity, the result is the **integer indefinite** value: `0x8000000000000000` for a 64-bit destination, `0x80000000` for 32 bits, and MXCSR.IE is set. No signal is raised by default. That value is also a legitimate result (−2⁶³), so check the range before converting if it matters.
- `cvtsi2sd` of 2⁵³+1 gives 2⁵³: a double has 53 significant bits, so large integers are rounded (in the MXCSR mode) when converted.
- `0.1` is not exact in binary; as a float it is further from 0.1 than as a double.

### Destination size

The destination register picks the integer size: `cvttsd2si eax, xmm0` gives an int32 (and, like every 32-bit write, zeroes bits 63..32 of `rax`), `cvttsd2si rax, xmm0` an int64. For the source of `cvtsi2sd`, a register names its size; **a memory operand needs `dword` or `qword`**, because NASM 3.01 silently picks `dword` for `cvtsi2sd xmm0, [n]`: with `n: dq 4294967296` it converts the low 32 bits and gives 0.0. Write `cvtsi2sd xmm0, qword [n]`.

## Unsigned 64-bit integers

`cvtsi2sd` and `cvttsd2si` treat integers as signed. For values with the top bit set, halve them first or shift the range:

```nasm
; conv2.asm - unsigned 64-bit integers <-> double without AVX-512
%include "ccall.inc"
extern printf

section .rodata
two63:  dq 9223372036854775808.0    ; 2^63
cstr fmt_u2d, "u64 %lu -> double %.1f", 10
cstr fmt_d2u, "double %.1f -> u64 %lu", 10
big:    dq 18000000000000000000.0

section .text
; u64_to_double: rax (unsigned) -> xmm0
u64_to_double:
    test rax, rax
    js .high                        ; top bit set: too big for cvtsi2sd
    cvtsi2sd xmm0, rax
    ret
.high:
    mov rcx, rax
    shr rcx, 1                      ; halve it...
    and eax, 1
    or rcx, rax                     ; ...keeping the lost bit for correct rounding
    cvtsi2sd xmm0, rcx
    addsd xmm0, xmm0                ; double it back
    ret

; double_to_u64: xmm0 (0 <= x < 2^64) -> rax, truncating
double_to_u64:
    movsd xmm1, [two63]
    ucomisd xmm0, xmm1
    jae .high
    cvttsd2si rax, xmm0
    ret
.high:
    subsd xmm0, xmm1                ; x - 2^63 fits in a signed integer
    cvttsd2si rax, xmm0
    btc rax, 63                     ; add 2^63 back by setting the top bit
    ret

global main
cfunc main
    mov rax, -1                     ; 18446744073709551615 unsigned
    mov rbx, rax
    call u64_to_double
    ccallf printf, {fmt_u2d, rbx}, {xmm0}
    mov rax, 12345678901234567890
    mov rbx, rax
    call u64_to_double
    ccallf printf, {fmt_u2d, rbx}, {xmm0}

    movsd xmm0, [big]
    call double_to_u64
    ccallf printf, {fmt_d2u, rax}, {qword [big]}
    xor eax, eax
cret
```
```text
u64 18446744073709551615 -> double 18446744073709551616.0
u64 12345678901234567890 -> double 12345678901234567168.0
double 18000000000000000000.0 -> u64 18000000000000000000
```

- `u64_to_double` halves the value, ORing the lost low bit back in ("round to odd") so the final rounding is still correct, converts, then doubles. This is what gcc emits for `(double)u64`.
- `double_to_u64` subtracts 2⁶³ for large values and puts the top bit back with `btc` ([[BT]]).
- For 32-bit unsigned values it is simpler: zero-extend to 64 bits (`mov eax, eax` or `mov eax, [x]`) and use the 64-bit `cvtsi2sd`.

## Packed conversions

Checked with gdb on this machine:

```nasm
; f: dd 1.5, -2.5, 3.7, 1e10      i: dd 1, -2, 3, 2147483647      d: dq 2.5, -1.25
    cvtps2dq xmm0, [f]      ; {2, -2, 4, -2147483648}   ties to even; 1e10 -> indefinite
    cvttps2dq xmm1, [f]     ; {1, -2, 3, -2147483648}
    cvtdq2ps xmm2, [i]      ; {1, -2, 3, 2.14748365e+09} (2147483647 rounds to 2^31)
    cvtps2pd xmm3, [f]      ; {1.5, -2.5}                low two floats only
    cvtdq2pd xmm4, [i]      ; {1, -2}
    cvtpd2ps xmm5, [d]      ; {2.5, -1.25, 0, 0}
    cvtpd2dq xmm6, [d]      ; {2, -1, 0, 0}
    movaps xmm9, [f]
    vcvtps2ph xmm7, xmm9, 0 ; halves 0x3e00 0xc100 0x4366 0x7c00 (1e10 overflows to inf)
    vcvtph2ps xmm8, xmm7    ; {1.5, -2.5, 3.69921875, inf}
```

Half precision (`_Float16`, 11 significant bits) is a storage format: F16C converts to and from it, arithmetic happens in float. The `vcvtps2ph` immediate is a rounding mode: 0 nearest, 1 down, 2 up, 3 truncate, 4 use MXCSR.

## Rounding without converting

To round a double to an integral double (floor, ceil, trunc, round-to-even) use [[ROUNDSD]] (SSE4.1). Before SSE4.1 the idiom was `cvttsd2si` + `cvtsi2sd`, which fails for values above 2⁶³ and loses the sign of −0.0.

## See also
- [[CVTSI2SD]], [[CVTTSD2SI]], [[CVTSD2SS]], [[ROUNDSD]]
- [[Doubles and SSE Registers]]
- [[Scalar Floating-Point Arithmetic#Precision]]
- [[SSE and SSE2 Overview]]
