---
tags: [instruction, floating-point, x87, family]
---
# x87 FPU

The x87 floating-point unit is the original x86 floating-point hardware (the 8087 coprocessor of 1980, built into the CPU since the 486). It has eight 80-bit registers used as a **stack**, and computes in 80-bit *extended precision* (64-bit significand). On x86-64 it is legacy: SSE2 does `float` and `double` arithmetic faster and more simply ([[SSE and SSE2 Overview]]). It is still used for C's `long double` on Linux, for a few operations SSE lacks (`fsin`, `fyl2x`, 80-bit intermediate precision), and in old code.

## The register stack

| Register | Meaning |
|---|---|
| `st0` … `st7` | the 8 data registers, 80 bits each, named **relative to the top of the stack**: `st0` is the top |
| status word | condition codes C0–C3, exception flags, TOP (which physical register is `st0`) |
| control word | precision control, rounding control, exception masks. Linux default `0x037F`: all masked, round to nearest, 64-bit significand |
| tag word | which registers are empty |

Loading a value **pushes** it: the old `st0` becomes `st1`. Instructions ending in `p` **pop** after operating. Pushing onto a full stack (8 values) or popping an empty one is a stack fault: the value becomes a NaN ("indefinite"), with no signal by default, which makes stack bugs hard to see. Every function must leave the stack empty (or holding only its return value, for `long double`).

The registers are also the MMX registers `mm0`–`mm7`; mixing MMX and x87 code needs `emms`. MMX is obsolete; use SSE2 integer instructions instead.

In gdb, `info float` shows the whole stack ([[Debugging with edb and gdb]]); `p $st0` prints the top value:

```text
  R7: Valid   0x4000a000000000000000 +2.5
=>R6: Valid   0xc000ecccccccccccd000 -3.700000000000000178
  R5: Empty   0x00000000000000000000
  ...
Status Word:         0x3000
                       TOP: 6
Control Word:        0x037f   IM DM ZM OM UM PM
                       PC: Extended Precision (64-bits)
                       RC: Round to nearest
```

(after `fld qword [a]` with 2.5 and `fld qword [b]` with −3.7; the arrow marks the top, `st0`. The −3.7 shows the double's rounding error carried into 80 bits.)

## The 80-bit format

| | `float` | `double` | x87 extended (`long double`) |
|---|---|---|---|
| Total bits | 32 | 64 | 80 (stored in 10 bytes, padded to 16 in C) |
| Significand | 24 bits | 53 bits | 64 bits (explicit integer bit) |
| Exponent | 8 bits | 11 bits | 15 bits |
| Decimal digits | ~7 | ~16 | ~19 |
| Range | ~1e±38 | ~1e±308 | ~1e±4932 |
| NASM | `dd 1.5` | `dq 1.5` | `dt 1.5` (`tword`) |

## The instructions

Load and store:

| Instruction | Does |
|---|---|
| `fld dword/qword/tword [m]`, `fld st(i)` | push a float, double, 80-bit value or a copy of `st(i)` |
| `fild word/dword/qword [m]` | push an integer, converted |
| `fst [m]` / `fstp [m]` | store `st0` (as float, double or with `fstp` 80-bit) / and pop |
| `fist [m]` / `fistp [m]` | store as integer, rounded with the control word's RC (nearest) / and pop |
| `fisttp [m]` | store as integer, **truncated**, and pop (SSE3) |
| `fxch st(i)` | swap `st0` and `st(i)` |
| `fldz`, `fld1`, `fldpi`, `fldl2e`, `fldl2t`, `fldlg2`, `fldln2` | push 0, 1, π, log₂e, log₂10, log₁₀2, ln 2 (to 64 bits) |
| `fcmovb`, `fcmove`, `fcmovbe`, `fcmovu`, `fcmovnb`… | conditional move into `st0` from `st(i)`, based on CF/ZF/PF |
| `ffree st(i)`, `fincstp`, `fdecstp` | stack housekeeping (rarely needed) |

Arithmetic (each has the forms `fadd [m]` = `st0 += m`, `fadd st0, st(i)`, `fadd st(i), st0`, `faddp st(i), st0` = `st(i) += st0` then pop, and `fiadd [m]` with an integer operand):

| Instruction | Does |
|---|---|
| `fadd`, `fsub`, `fmul`, `fdiv` | the four operations |
| `fsubr`, `fdivr` | reversed: `st0 = m - st0`, `st0 = m / st0` |
| `fsqrt`, `fabs`, `fchs` | square root, absolute value, change sign of `st0` |
| `frndint` | round `st0` to an integer value using RC |
| `fprem`, `fprem1` | partial remainder (`fmod`) / IEEE remainder |
| `fscale` | `st0 = st0 * 2^trunc(st1)` |
| `fxtract` | split into exponent and significand |

Transcendental (no SSE equivalent):

| Instruction | Does |
|---|---|
| `fsin`, `fcos`, `fsincos` | sine, cosine (`fsincos` pushes both) of `st0` in radians, \|x\| < 2⁶³ |
| `fptan` | tangent; pushes 1.0 afterwards |
| `fpatan` | `st1 = atan2(st1, st0)`, pop |
| `f2xm1` | `2^st0 − 1` for −1 ≤ st0 ≤ 1 |
| `fyl2x` | `st1 = st1 * log2(st0)`, pop |
| `fyl2xp1` | `st1 = st1 * log2(st0 + 1)`, pop; accurate near 0 |

Compare:

| Instruction | Does |
|---|---|
| `fcomi st0, st(i)` / `fcomip` | compare, set **ZF PF CF in rflags** like `comisd` (P6 and later) |
| `fucomi` / `fucomip` | the same, no exception for quiet NaN |
| `fcom`, `fcomp`, `fcompp`, `fucom…`, `ftst`, `fxam` | old forms: set C0–C3 in the status word; read with `fnstsw ax` + `sahf` |

After `fcomi st0, st1`, branch with `ja`/`jb`/`jp` exactly as after `ucomisd`: see [[Floating-Point Comparisons]]. Checked with gdb: `fld 2.0`, `fld 5.0`, `fcomi st0, st1` leaves all three flags clear (5 > 2); `fcomip` with a NaN sets ZF, PF and CF.

Control:

| Instruction | Does |
|---|---|
| `fninit` / `finit` | reset the FPU: empty stack, control word `0x037F` |
| `fnstcw [m16]` / `fldcw [m16]` | store / load the control word |
| `fnstsw ax` / `fnstsw [m16]` | store the status word |
| `fnclex` | clear exception flags |
| `fwait` | wait for pending exceptions (the `fn…` forms skip it) |
| `fxsave` / `fxrstor [m512]` | save / restore x87, MMX, SSE state (16-byte aligned area) |

## A working example

```nasm
; x87.asm - 80-bit extended precision with the x87 FPU
%include "ccall.inc"
extern printf

section .rodata
three:  dq 3.0
two:    dd 2                            ; integers, for fild / fidiv
six:    dd 6
cstr fmt_ld,  "1/3 as long double = %.25Lf", 10
cstr fmt_d,   "1/3 as double      = %.25f", 10
cstr fmt_sq,  "sqrt(2) (x87)      = %.20Lf", 10
cstr fmt_sin, "sin(pi/6)  fsin    = %.20f", 10

section .bss
result: resq 1

section .text
global main
cfunc main
    ; 1/3 in 80-bit precision, passed to printf as a long double
    fld1                            ; st0 = 1.0
    fdiv qword [three]              ; st0 = 1.0 / 3.0 (64-bit mantissa)
    sub rsp, 24                     ; 16 bytes for the argument, keeps rsp 16-aligned
    fstp tword [rsp]                ; store 80 bits and pop the stack
    lea rdi, [fmt_ld]
    xor eax, eax                    ; no xmm arguments
    call printf                     ; long double arguments go on the stack
    add rsp, 24

    ; the same in a double, for comparison
    fld1
    fdiv qword [three]
    fstp qword [result]             ; round to 64-bit double
    ccallf printf, {fmt_d}, {qword [result]}

    ; square root of an integer
    fild dword [two]                ; st0 = 2.0
    fsqrt
    sub rsp, 24
    fstp tword [rsp]
    lea rdi, [fmt_sq]
    xor eax, eax
    call printf
    add rsp, 24

    ; fsin: pi/6, result converted to double for printf
    fldpi                           ; st0 = pi (to 64 bits)
    fidiv dword [six]               ; st0 = pi / 6
    fsin                            ; st0 = sin(st0)
    fstp qword [result]
    ccallf printf, {fmt_sin}, {qword [result]}
    xor eax, eax
cret
```
```text
1/3 as long double = 0.3333333333333333333423684
1/3 as double      = 0.3333333333333333148296163
sqrt(2) (x87)      = 1.41421356237309504876
sin(pi/6)  fsin    = 0.50000000000000000000
```

What it shows:

- `1/3` in extended precision is correct to about 19 digits, in double precision to about 16.
- **Passing a `long double` to C.** It is not passed in a register: the System V ABI puts it on the stack in 16 bytes (10 used), as a memory argument. The program reserves 24 bytes (16 for the value, 8 to keep `rsp` 16-byte aligned at the `call`: `cfunc` leaves `rsp` at 8 mod 16), stores with `fstp tword [rsp]`, and calls `printf` itself with `al = 0` because no `xmm` registers are used. [[ccall]] and [[ccallf]] cannot pass `long double`, since they align the stack themselves and would move the argument.
- **Converting back to double**: `fstp qword [result]` rounds to 64 bits, and [[ccallf]] passes it normally. This is the easy way to use an x87-only operation (`fsin`) in an SSE program.
- A `long double` function result comes back in `st0`, and a C function returning `long double` leaves it there for you to `fstp`.
- `fsin` gives 0.5 for π/6 here, but its argument reduction uses a 66-bit π, so it is inaccurate for large arguments (|x| far beyond 2π). glibc's `sin` (via [[ccallf]]) is accurate to within 1 ulp over the whole range and usually faster. Use `fsin` for small arguments or when you need no library at all.

## Why it is legacy on x86-64

- **Stack architecture**: operands must be shuffled with `fxch` and the stack depth tracked by hand; SSE has 16 directly addressable registers.
- **No SIMD**: one value at a time, against 2–16 in SSE/AVX.
- **Double rounding**: computing in 80 bits and storing as `double` rounds twice, which can differ from a correctly rounded double result. SSE2 gives exactly the IEEE `double` results, the same on every machine.
- **Slower** on modern cores, and none of the newer extensions (FMA, AVX) apply to it.
- **The ABI chose SSE**: System V passes `float`/`double` in `xmm` registers, so x87 values must go through memory to meet C.

Use it for `long double` interoperation, 80-bit intermediates in a careful numeric routine, or to read and port old 32-bit code. Write new floating-point code with SSE2 or AVX.

## Pitfalls

- Every `fld` needs a matching pop. A function that leaves values on the stack eventually corrupts its callers' computations with NaNs.
- NASM operand order follows Intel: `fsub st0, st1` is `st0 = st0 − st1`, and `fsubrp st1, st0` is `st1 = st0 − st1` then pop. GNU `as` (AT&T syntax) historically swaps the meaning of `fsubr`/`fsub` with register operands: be careful when porting ([[GAS vs NASM Syntax]]).
- Memory operands need a size: `fld qword [x]`, `fild dword [n]`, `fstp tword [rsp]`.
- `fist` rounds to nearest by default; use `fisttp` (SSE3) for C-style truncation. Checked: −3.7 gives −3 with `fisttp`, and 2.5·(−3.7) = −9.25 gives −9 with `fistp`.
- The x87 control word and status word are separate from MXCSR: changing the rounding mode in one does not affect the other.

## See also
- [[SSE and SSE2 Overview]], [[Scalar Floating-Point Arithmetic]]
- [[Doubles and SSE Registers]]
- [[Floating-point Constants]]: `dt` for 80-bit constants
- [[Data Definition Pseudo-instructions]]
- [[Registers and Calling Conventions]], [[Stack Alignment]]
