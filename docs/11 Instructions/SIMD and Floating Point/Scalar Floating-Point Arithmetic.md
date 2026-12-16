---
tags: [instruction, simd, floating-point, family]
---
# Scalar Floating-Point Arithmetic

The SSE scalar instructions do one `double` (`…sd`) or one `float` (`…ss`) operation in the low lane of an `xmm` register. They are what a C compiler emits for `double` arithmetic on x86-64, and what you use for floating-point work in assembly. Results follow IEEE 754: correctly rounded in the MXCSR rounding mode, with infinities, NaNs, signed zeros and denormals.

## The instructions

| Instruction | Operands | Does | Ext. | Note |
|---|---|---|---|---|
| `addsd` / `addss` | `xmm, xmm/m64` (`m32`) | `dst = dst + src` | SSE2 / SSE | [[ADDSD]] |
| `subsd` / `subss` | `xmm, xmm/m` | `dst = dst - src` | SSE2 / SSE | [[SUBSD]] |
| `mulsd` / `mulss` | `xmm, xmm/m` | `dst = dst * src` | SSE2 / SSE | [[MULSD]] |
| `divsd` / `divss` | `xmm, xmm/m` | `dst = dst / src` | SSE2 / SSE | [[DIVSD]] |
| `sqrtsd` / `sqrtss` | `xmm, xmm/m` | `dst = sqrt(src)` | SSE2 / SSE | [[SQRTSD]] |
| `minsd` / `minss` | `xmm, xmm/m` | `dst = dst < src ? dst : src` | SSE2 / SSE | [[MINSD]] |
| `maxsd` / `maxss` | `xmm, xmm/m` | `dst = dst > src ? dst : src` | SSE2 / SSE | [[MINSD]] |
| `rcpss` | `xmm, xmm/m32` | approximate `1/src` (12 bits) | SSE | [[Packed Floating-Point Arithmetic]] |
| `rsqrtss` | `xmm, xmm/m32` | approximate `1/sqrt(src)` (12 bits) | SSE | [[Packed Floating-Point Arithmetic]] |
| `roundsd` / `roundss` | `xmm, xmm/m, imm8` | round to an integer value | SSE4.1 | [[ROUNDSD]] |
| `vfmadd…sd` / `…ss` | `xmm, xmm, xmm/m` | `a*b + c` with one rounding | FMA | [[FMA Instructions]] |
| `comisd`, `ucomisd` / `…ss` | `xmm, xmm/m` | compare, set ZF PF CF | SSE2 / SSE | [[COMISD]] |
| `cmpsd` / `cmpss` | `xmm, xmm/m, imm8` | compare, write an all-ones/zero mask | SSE2 / SSE | [[Floating-Point Comparisons]] |

There is no scalar absolute value, negation or copysign instruction: these are bit operations on the sign bit with [[XORPS]]/`andpd`. There is no scalar integer-power, exponential or trigonometric instruction: call libm (`pow`, `exp`, `sin`) with [[ccallf]], or use the [[x87 FPU]]'s `fsin`.

Rules shared by all of them:

- **Legacy form** `addsd xmm1, xmm2/m64`: two operands, the destination is also the first source; bits 127..64 of the destination are kept.
- **VEX form** `vaddsd xmm1, xmm2, xmm3/m64` (AVX): three operands; bits 127..64 come from `xmm2`, bits 255..128 are zeroed. See [[SSE and SSE2 Overview#Two encodings - legacy SSE and VEX]].
- A memory source is 8 bytes (`sd`) or 4 bytes (`ss`), with no alignment requirement. NASM infers the size; `qword [x]` is accepted too.
- No `rflags` bits change (only the compares set flags). Exceptions set sticky flags in MXCSR.
- There are no immediates: constants live in memory (`dq 2.5`) or are built in a general register and moved with [[MOVQ]]. See [[Doubles and SSE Registers#Double constants]].

## A worked example

Evaluate a quadratic `a·x² + b·x + c` in Horner form, `(a·x + b)·x + c`, and print it:

```nasm
    movsd xmm0, [a]         ; xmm0 = a
    mulsd xmm0, [x]         ; a*x
    addsd xmm0, [b]         ; a*x + b
    mulsd xmm0, [x]         ; (a*x + b)*x
    addsd xmm0, [c]         ; + c
    ccallf printf, {fmt}, {xmm0}
```

The [[ADDSD]], [[MULSD]] and [[DIVSD]] notes have complete programs.

## Special values

IEEE 754 doubles have values beyond ordinary numbers. Each is a specific bit pattern (sign bit, 11-bit exponent, 52-bit fraction):

| Value | Bits (hex) | Produced by |
|---|---|---|
| +0.0 | `0000000000000000` | `xorpd xmm0, xmm0` |
| −0.0 | `8000000000000000` | `-1.0 * 0.0`, `-0.0` literal; compares equal to +0.0 |
| +∞ | `7FF0000000000000` | `1.0 / 0.0`, overflow (`1e308 * 10`) |
| −∞ | `FFF0000000000000` | `-1.0 / 0.0`, `1.0 / -0.0` |
| NaN (quiet) | exponent all 1, fraction ≠ 0 | `0.0 / 0.0`, `inf - inf`, `sqrt(-1)`, `0 * inf` |
| "real indefinite" | `FFF8000000000000` | the default NaN the CPU produces; C prints it as `-nan` |
| denormal (subnormal) | exponent 0, fraction ≠ 0 | results smaller than `DBL_MIN` = 2.2250738585072014e-308 |
| `DBL_MAX` | `7FEFFFFFFFFFFFFF` | 1.7976931348623157e+308 |

In NASM write them as `dq 0.0`, `dq -0.0`, `dq __?Infinity?__`, `dq -__?Infinity?__`, `dq __?QNaN?__`, `dq __?SNaN?__`; see [[Floating-point Constants]].

Rules worth remembering:

- **NaN is not equal to anything, itself included.** Every ordered comparison with a NaN is false. `ucomisd` reports "unordered" with PF=1: see [[Floating-Point Comparisons]].
- **NaN propagates**: any arithmetic with a NaN operand returns a NaN. With two NaN operands the first source's NaN is returned.
- **−0.0 == +0.0** in comparisons, but `1/−0.0 = −∞`, and the sign shows in `printf` (`-0`).
- With exceptions masked (the default), none of these trap: the program carries on with the special value. The MXCSR flags record that it happened.

This program produces each special value and prints it with its bit pattern:

```nasm
; special.asm - infinities, NaN, negative zero and denormals
%include "ccall.inc"
extern printf

section .rodata
cstr fmt, "%-22s = %-14g bits 0x%016lx", 10
cstr s_inf,  "1.0 / 0.0"
cstr s_ninf, "-1.0 / 0.0"
cstr s_nan,  "0.0 / 0.0"
cstr s_sqrt, "sqrt(-1.0)"
cstr s_nz,   "-1.0 * 0.0"
cstr s_inv,  "1.0 / -0.0"
cstr s_den,  "DBL_MIN / 4"
cstr s_ftz,  "DBL_MIN / 4, FTZ on"
cstr s_daz,  "denormal * 1.0, DAZ on"
cstr fmt_eq, "-0.0 == 0.0 ? %s;  NaN == NaN ? %s", 10
cstr yes, "yes"
cstr no,  "no"
one:     dq 1.0
mone:    dq -1.0
dblmin:  dq 2.2250738585072014e-308
four:    dq 4.0

section .bss
csr:     resd 1
saved:   resd 1
tmp:     resq 1

section .text
; show LABEL - print the double in xmm0 with its bit pattern
%macro show 1
    movq rbx, xmm0
    movsd [tmp], xmm0
    ccallf printf, {fmt, %1, rbx}, {qword [tmp]}
%endmacro

global main
cfunc main
    xorpd xmm1, xmm1                ; +0.0
    movsd xmm0, [one]
    divsd xmm0, xmm1
    show s_inf
    xorpd xmm1, xmm1
    movsd xmm0, [mone]
    divsd xmm0, xmm1
    show s_ninf
    xorpd xmm0, xmm0
    divsd xmm0, xmm0
    show s_nan
    movsd xmm1, [mone]
    sqrtsd xmm0, xmm1
    show s_sqrt
    xorpd xmm1, xmm1
    movsd xmm0, [mone]
    mulsd xmm0, xmm1
    show s_nz
    xorpd xmm1, xmm1
    mulsd xmm1, [mone]              ; xmm1 = -0.0
    movsd xmm0, [one]
    divsd xmm0, xmm1
    show s_inv
    movsd xmm0, [dblmin]
    divsd xmm0, [four]
    show s_den

    stmxcsr [saved]
    mov eax, [saved]
    or eax, 1 << 15                 ; FTZ: flush denormal results to zero
    mov [csr], eax
    ldmxcsr [csr]
    movsd xmm0, [dblmin]
    divsd xmm0, [four]
    ldmxcsr [saved]
    show s_ftz

    movsd xmm2, [dblmin]
    divsd xmm2, [four]              ; a denormal (FTZ off again)
    mov eax, [saved]
    or eax, 1 << 6                  ; DAZ: treat denormal inputs as zero
    mov [csr], eax
    ldmxcsr [csr]
    movsd xmm0, xmm2
    mulsd xmm0, [one]
    ldmxcsr [saved]
    show s_daz

    ; comparisons: -0.0 equals +0.0, NaN equals nothing
    xorpd xmm0, xmm0
    movsd xmm1, [mone]
    mulsd xmm1, xmm0                ; -0.0
    lea r12, [yes]
    lea r13, [no]
    ucomisd xmm0, xmm1
    mov rsi, r13
    jne .ne1
    jp .ne1
    mov rsi, r12
.ne1:
    mov r14, rsi
    xorpd xmm0, xmm0
    divsd xmm0, xmm0                ; NaN
    ucomisd xmm0, xmm0
    mov rdx, r13
    jne .ne2
    jp .ne2
    mov rdx, r12
.ne2:
    ccall printf, fmt_eq, r14, rdx
    xor eax, eax
cret
```
```text
1.0 / 0.0              = inf            bits 0x7ff0000000000000
-1.0 / 0.0             = -inf           bits 0xfff0000000000000
0.0 / 0.0              = -nan           bits 0xfff8000000000000
sqrt(-1.0)             = -nan           bits 0xfff8000000000000
-1.0 * 0.0             = -0             bits 0x8000000000000000
1.0 / -0.0             = -inf           bits 0xfff0000000000000
DBL_MIN / 4            = 5.56268e-309   bits 0x0004000000000000
DBL_MIN / 4, FTZ on    = 0              bits 0x0000000000000000
denormal * 1.0, DAZ on = 0              bits 0x0000000000000000
-0.0 == 0.0 ? yes;  NaN == NaN ? no
```

Notes on the program:

- `show` is a local macro (see [[Multi-line Macros]]). It keeps the raw bits with `movq rbx, xmm0` ([[MOVQ]]) and stores the double to memory, because `printf` destroys every `xmm` register.
- Each value is recomputed from scratch: after a `ccallf` nothing in `xmm0`–`xmm15` survives.
- The `%g` conversion prints `-nan` for the default NaN because its sign bit is set.

### Denormals, FTZ and DAZ

A denormal (subnormal) number has the smallest exponent and no implicit leading 1 bit, so it trades precision for range: doubles go down to about 4.9e-324 instead of stopping at 2.2e-308. They are correct IEEE behaviour, but on many CPUs an operation that produces or consumes one takes a slow microcode path (often around 100 cycles on Intel; less on recent AMD).

Two MXCSR bits turn them off, at the cost of IEEE conformance:

| Bit | Name | Effect |
|---|---|---|
| 15 | FTZ (flush to zero) | a denormal **result** becomes ±0.0 (and UE, PE are set) |
| 6 | DAZ (denormals are zero) | a denormal **input** is read as ±0.0 |

The program above shows both: `DBL_MIN / 4` is the denormal `5.56268e-309`, or 0 with FTZ; multiplying a denormal by 1.0 with DAZ on gives 0. Audio and graphics code sets both for speed (gcc's `-ffast-math` does it at program start). Set them with `ldmxcsr`, as shown in [[SSE and SSE2 Overview#MXCSR - the SSE control and status register]].

## Precision

- A `double` has 53 significant bits (about 15.9 decimal digits); a `float` has 24 (about 7.2). See [[CVTSD2SS]] for `0.1` stored both ways.
- Each operation is rounded once. A sequence of operations accumulates rounding errors, and the order matters: `(a + b) + c` may differ from `a + (b + c)`. [[FMA Instructions]] fuse a multiply and an add into a single rounding.
- Integers up to 2⁵³ are exact in a double; above that, not every integer is representable ([[CVTSI2SD]] shows 2⁵³+1).
- `0.1` has no exact binary representation; `0.1 + 0.2 != 0.3`.

## Performance (typical)

On recent cores (Zen 3, Intel Skylake and later) `addsd`, `mulsd` and FMA have a latency of about 3–5 cycles and two can start per cycle. `divsd` is slower (about 13–15 cycles latency) and `sqrtsd` slower still (about 15–20). Multiplying by a reciprocal constant (`mulsd xmm0, [one_third]`) is faster than dividing, but not exactly equal unless the divisor is a power of two. See [[Instruction Performance Basics]].

## See also
- [[Doubles and SSE Registers]]: doubles in nasmkit programs
- [[Packed Floating-Point Arithmetic]]: the same operations on 2 or 4 lanes
- [[Floating-Point Comparisons]], [[Conversion Instructions]]
- [[SSE and SSE2 Overview]]
- [[ccallf]]: calling libm and printf with doubles
- [[x87 FPU]]: 80-bit extended precision
