---
tags: [instruction, simd, floating-point, family]
---
# FMA Instructions

A fused multiply-add computes `a * b + c` with a **single rounding** at the end: the product is kept exact (106 bits for doubles) and only the final sum is rounded. It is faster than a separate multiply and add (one instruction, the latency of one multiply) and more accurate. The FMA3 extension (Intel Haswell, AMD Piledriver and later; this Zen 3 has it) provides it for scalar and packed float and double, in `xmm` and `ymm` registers, VEX-encoded only.

C exposes it as `fma(a, b, c)` in libm, and compilers contract `a*b + c` into FMA instructions with `-mfma` (or `-march=native`).

## Naming - vfmadd132sd, 213, 231

Each operation comes in three operand orders. The three digits say which operands are multiplied and which is added, numbering the operands 1, 2, 3 in the order they are written: **the first two digits are multiplied, the third is added**, and the result always goes into operand 1.

| Form | Computes | Typical use |
|---|---|---|
| `vfmadd132sd x1, x2, x3` | `x1 = x1 * x3 + x2` | the value in `x1` is multiplied, the addend is a register |
| `vfmadd213sd x1, x2, x3` | `x1 = x2 * x1 + x3` | the addend may come from memory: `vfmadd213sd xmm0, xmm1, [c]` |
| `vfmadd231sd x1, x2, x3` | `x1 = x2 * x3 + x1` | **accumulate**: `x1 += x2 * x3`, as in a dot product |

Only operand 3 may be memory. Pick the form in which the value you want to overwrite is operand 1 and the memory operand (if any) is operand 3.

Checked with `x1 = 2.0`, `x2 = 3.0`, `x3 = 5.0`:

| Instruction | Formula | Result |
|---|---|---|
| `vfmadd132sd xmm1, xmm2, xmm3` | 2·5 + 3 | 13 |
| `vfmadd213sd xmm1, xmm2, xmm3` | 3·2 + 5 | 11 |
| `vfmadd231sd xmm1, xmm2, xmm3` | 3·5 + 2 | 17 |
| `vfnmadd231sd xmm1, xmm2, xmm3` | −(3·5) + 2 | −13 |
| `vfmsub231sd xmm1, xmm2, xmm3` | 3·5 − 2 | 13 |
| `vfnmsub231sd xmm1, xmm2, xmm3` | −(3·5) − 2 | −17 |
| `vfmaddsub231pd xmm1, xmm2, xmm3` (both lanes as above) | lane 0: 3·5 − 2, lane 1: 3·5 + 2 | {13, 17} |
| `vfmsubadd231pd xmm1, xmm2, xmm3` | lane 0: 3·5 + 2, lane 1: 3·5 − 2 | {17, 13} |

## The instructions

Every row exists with each of `132`, `213`, `231`, and the suffixes `sd`, `ss` (scalar, `xmm` only), `pd`, `ps` (packed, `xmm` or `ymm`).

| Base name | Computes | Example |
|---|---|---|
| `vfmadd` | `a*b + c` | `vfmadd231pd ymm0, ymm1, [x]` |
| `vfmsub` | `a*b − c` | `vfmsub213sd xmm0, xmm1, xmm2` |
| `vfnmadd` | `−(a*b) + c` | `vfnmadd231ps ymm0, ymm1, ymm2` |
| `vfnmsub` | `−(a*b) − c` | `vfnmsub132sd xmm0, xmm1, xmm2` |
| `vfmaddsub` | packed only: even lanes `a*b − c`, odd lanes `a*b + c` | complex multiplication |
| `vfmsubadd` | packed only: even lanes `a*b + c`, odd lanes `a*b − c` | |

For the scalar forms the upper bits of operand 1 are kept (bits 127..64 for `sd`) and bits 255..128 zeroed, like other VEX scalar instructions. No flags are affected; MXCSR flags are raised as for one rounding. AMD's older FMA4 (four operands, `vfmaddsd x1, x2, x3, x4`) is not reported by Zen CPUs and should not be used: on this Zen 3, `vfmaddsd xmm0, xmm1, xmm2, xmm3` assembles but dies with `SIGILL`.

## Why one rounding matters

```nasm
; fma.asm - fused multiply-add rounds once; mulsd + addsd rounds twice
%include "ccall.inc"
extern printf

section .rodata
a:      dq 0x1.00000004p+0          ; 1 + 2^-30, as a hex float
c:      dq -0x1.00000008p+0         ; -(1 + 2^-29)
cstr fmt_two, "mulsd, addsd:  a*a + c = %g", 10
cstr fmt_one, "vfmadd213sd:   a*a + c = %g   (2^-60 = %g)", 10
cstr fmt_err, "rounding error of p = a*a: %g", 10

section .text
global main
cfunc main
    ; two roundings: a*a is rounded to 53 bits, losing the 2^-60 term
    movsd xmm0, [a]
    mulsd xmm0, xmm0                ; xmm0 = round(a*a) = 1 + 2^-29
    addsd xmm0, [c]                 ; = 0
    ccallf printf, {fmt_two}, {xmm0}

    ; one rounding: the exact product goes into the add
    movsd xmm0, [a]
    movsd xmm1, [a]
    vfmadd213sd xmm0, xmm1, [c]     ; xmm0 = xmm1 * xmm0 + [c]
    ccallf printf, {fmt_one}, {xmm0, 8.673617379884035e-19}

    ; the classic use: the exact error of a product
    movsd xmm0, [a]
    movsd xmm2, xmm0
    mulsd xmm2, xmm0                ; p = round(a*a)
    vfmsub231sd xmm2, xmm0, xmm0    ; xmm2 = a*a - p, computed exactly
    ccallf printf, {fmt_err}, {xmm2}
    xor eax, eax
cret
```
```text
mulsd, addsd:  a*a + c = 0
vfmadd213sd:   a*a + c = 8.67362e-19   (2^-60 = 8.67362e-19)
rounding error of p = a*a: 8.67362e-19
```

With `a = 1 + 2⁻³⁰`, the exact `a·a = 1 + 2⁻²⁹ + 2⁻⁶⁰`. A double holds 53 significant bits, so `mulsd` rounds away the 2⁻⁶⁰ term, and adding `−(1 + 2⁻²⁹)` gives 0. The fused version keeps the exact product and returns 2⁻⁶⁰ exactly.

The last line is the important application: `vfmsub231sd xmm2, xmm0, xmm0` with `xmm2 = p = round(a·a)` computes `a·a − p` exactly. That is the rounding error of the multiplication, which double-double arithmetic, accurate dot products and polynomial evaluation use to recover lost precision.

The program writes the constants as NASM hexadecimal floats (`0x1.00000004p+0` = 1 + 2⁻³⁰): exact, unlike a decimal literal that may need rounding. See [[Floating-point Constants]].

## Typical use - Horner polynomial and dot product

```nasm
    ; p(x) = ((c3*x + c2)*x + c1)*x + c0,  x in xmm1
    movsd xmm0, [c3]
    vfmadd213sd xmm0, xmm1, [c2]    ; xmm0 = x*xmm0 + c2
    vfmadd213sd xmm0, xmm1, [c1]
    vfmadd213sd xmm0, xmm1, [c0]

    ; dot product, 4 doubles per step: acc += x[i] * y[i]
    vxorpd ymm0, ymm0, ymm0
.loop:
    vmovupd ymm1, [rsi + rax*8]
    vfmadd231pd ymm0, ymm1, [rdi + rax*8]
    add rax, 4
    cmp rax, rcx
    jb .loop
```

A loop with a single accumulator is limited by the FMA latency (about 4–5 cycles on current CPUs), while two FMAs can start every cycle. Using 4–8 independent accumulators (`ymm0`–`ymm7`) and adding them at the end makes such a loop several times faster. See [[Instruction Performance Basics]].

## Pitfalls

- Results differ (slightly, and usually for the better) from separate multiply and add. Code that must reproduce bit-exact results of another program must use the same choice.
- `-ffast-math`-style reasoning about `a*b - a*b == 0` fails with FMA: `vfmsub` of `a*b` and the rounded `a*b` is the rounding error, not 0.
- Do not confuse operand orders: `132` and `213` both overwrite operand 1 but with different roles. When in doubt use `231` for accumulation and `213` for Horner.

## See also
- [[Scalar Floating-Point Arithmetic]], [[Packed Floating-Point Arithmetic]]
- [[AVX and AVX2]], [[AVX-512 Overview]]
- [[CPU Feature Detection]]: FMA is CPUID leaf 1 ECX bit 12
- [[ADDSD]], [[MULSD]]
