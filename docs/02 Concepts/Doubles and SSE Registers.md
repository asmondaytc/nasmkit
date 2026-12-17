---
tags: [concept, floating-point]
---
# Doubles and SSE Registers

Floating-point arithmetic on x86-64 uses the **SSE registers** `xmm0`–`xmm15`, not the general-purpose registers. Each is 128 bits wide; for scalar `double` work only the low 64 bits matter. This note covers the instructions you need for `double` values, converting between integers and doubles, and passing doubles to C with [[ccallf]].

## The registers

- `xmm0`–`xmm15`: 16 registers, 128 bits each. A `double` occupies the low 64 bits.
- C passes the first eight floating-point arguments in `xmm0`–`xmm7` and returns a `double` in `xmm0`.
- **All `xmm` registers are caller-saved**: a C function may change any of them. Store doubles you need across a `ccall` in memory.
- System calls and most library macros leave the `xmm` registers alone: the io, file and terminal macros do not change them ([[strlen]], [[str_chr]] and [[mem_eq]] use a few but restore them). Some library macros do change them, and each one's note says which ([[Clobbered Registers]]): [[print]], [[sprint]] and [[buf_print]] count on `xmm0`–`xmm7` (used to format doubles), [[mem_find]], [[mem_find_nocase]] and [[mem_count]] `xmm0`–`xmm7`, [[mem_chr]] and [[mem_rchr]] `xmm0`, `xmm1` (the `ymm` registers on AVX2 CPUs), [[ini_load]] and [[ini_parse]] up to `xmm8`, [[rand_double]] `xmm0`, `xmm1`, and the `sha256` and [[regex.inc]] macros the `xmm` registers. [[ccall]] and [[ccallf]] call C, so treat every `xmm` register as destroyed by them.

## The instructions

The `sd` suffix means "scalar double": one 64-bit double in the low half of the register.

| Instruction | Does |
|---|---|
| `movsd xmm0, [x]` / `movsd [x], xmm0` | load / store a double (8 bytes) |
| `movsd xmm1, xmm0` | copy a double between registers |
| `movq xmm0, rax` / `movq rax, xmm0` | copy the 64 raw bits between a general register and an `xmm` register |
| `addsd`, `subsd`, `mulsd`, `divsd` `xmm0, xmm1/[mem]` | `xmm0 = xmm0 op src` |
| `sqrtsd xmm0, xmm1/[mem]` | `xmm0 = sqrt(src)` |
| `minsd`, `maxsd` | minimum, maximum |
| `ucomisd xmm0, xmm1` | compare; sets ZF, CF, PF like an **unsigned** compare |
| `cvtsi2sd xmm0, rax` | signed 64-bit integer → double |
| `cvttsd2si rax, xmm0` | double → integer, **truncating** toward zero (C's cast) |
| `cvtsd2si rax, xmm0` | double → integer, rounding to nearest (even) |
| `cvtss2sd xmm0, xmm0` / `cvtsd2ss` | `float` ↔ `double` |
| `xorpd xmm0, xmm0` | `xmm0 = 0.0` |

After `ucomisd`, branch with the unsigned conditions: `ja`, `jae`, `jb`, `jbe`, `je`, `jne`. `jg`/`jl` test the wrong flags.

If either value is NaN, the comparison is "unordered" and sets ZF, CF and PF all to 1. That makes **`jb`, `jbe` and `je` jump as if the comparison were true**, which is rarely what you want. Only `ja` and `jae` (and `jne`) are false for NaN. Either test `jp` first (`jp .unordered`), or arrange the comparison so the "true" branch uses `ja`/`jae`: to test `a < b`, write `ucomisd xmm_b, xmm_a` then `ja`. The full table is in [[Floating-Point Comparisons]] and [[COMISD]].

**With `proc.inc`, let the macros do this.** The `f` operators of [[if|.if]], [[while|.while]] and the other control-flow macros emit `ucomisd` and the right jumps, including the NaN handling, so you never have to pick a `jcc`:

```nasm
    .if xmm0 f< qword [limit]       ; ucomisd xmm0,[limit] / jp ..end / jae ..end
        ...
    .endif
    .if xmm0 f!= xmm0               ; true only for NaN
        ...
    .endif
```

The left side must be an `xmm` register, the right side an `xmm` register or a `qword [...]`. With a NaN every comparison is false except `f!=`, as in C. Hand-written `ucomisd` and `jcc`, as described above, is still what runs underneath.

## Double constants

There is no instruction that loads a floating-point immediate. Three ways to get a constant into an `xmm` register:

```nasm
section .rodata
pi:     dq 3.141592653589793        ; 1. in memory: dq understands decimal points
...
    movsd xmm0, [pi]

    mov rax, __?float64?__(2.5)     ; 2. the bit pattern as a 64-bit integer
    movq xmm1, rax

    xorpd xmm2, xmm2                ; 3. zero is special
```

`__?float64?__(x)` is NASM's operator that turns a floating-point literal into its 64-bit IEEE bit pattern. The value must be written with a decimal point or exponent (`2.0`, `1e3`): `__?float64?__(2)` is an error, "expecting floating-point number".

## Arithmetic without a library

```nasm
; cmpd.asm - divide, square root and compare doubles without any library
%include "io.inc"

section .rodata
a:      dq 10.0
b:      dq 4.0

section .text
global _start
_start:
    movsd xmm0, [a]
    divsd xmm0, [b]             ; xmm0 = 2.5
    sqrtsd xmm1, [b]            ; xmm1 = 2.0
    ucomisd xmm0, xmm1          ; compare: sets ZF, CF (like unsigned cmp)
    jbe .not_bigger             ; so use ja/jb/jae/jbe, not jg/jl
    print_lit "10/4 > sqrt(4)", 10
.not_bigger:
    mov rax, 1000
    cvtsi2sd xmm2, rax
    mulsd xmm2, xmm0            ; 2500.0
    cvttsd2si rbx, xmm2         ; back to an integer
    print_udec rbx
    print_nl
    sys_exit 0
```

```text
10/4 > sqrt(4)
2500
```

To print a double, pass its 64-bit pattern to [[print]] with `%f` or `%e`: a `qword [mem]` holding it, or a general register after `movq rax, xmm0`. Width and precision work as in C:

```nasm
    movq rax, xmm0              ; 2.5
    print "%f %.2f %e\n", rax, qword [b], rax
```
```text
2.500000 4.00 2.500000e+00
```

## Passing doubles to C: ccallf

[[ccallf]] takes two brace groups: the integer/pointer arguments and the double arguments, in their own order:

```nasm
    ccallf FUNC, {int args}, {double args}
```

Each double argument may be:

| Form | Example |
|---|---|
| a literal with a decimal point | `1.0`, `-0.5`, `2.5e3` |
| a `%define`d literal | `%define RADIUS 2.5` then `RADIUS`; `-HALF` works too |
| an `xmm` register | `xmm0`, `xmm9` |
| a 64-bit memory operand holding a double | `qword [pi]`, `qword [rbx + Pt.y]` |

Like the integer arguments, the doubles go through the stack, so `{xmm1, xmm0}` (crossed over) is safe. `al` is set to the number of doubles, which variadic functions like `printf` need. `r11` is used as scratch while loading literals, so it may not be an argument. A double result comes back in `xmm0`.

A complete program (with `-lm` for `sqrt`):

```nasm
; dbl.asm - double-precision arithmetic with SSE registers
; nk-libs: -lm
%include "ccall.inc"
extern printf, sqrt

%define RADIUS 2.5

section .rodata
pi:     dq 3.141592653589793    ; a double in memory
cstr fmt_area, "area of a circle with radius %.2f = %.4f", 10
cstr fmt_hyp,  "hypotenuse of %d and %d = %f", 10
cstr fmt_int,  "cvttsd2si(-7.9) = %ld", 10

section .text
global main
cfunc main
    ; area = pi * r * r
    mov rax, __?float64?__(RADIUS)  ; the bit pattern of 2.5
    movq xmm1, rax                  ; xmm1 = 2.5
    movsd xmm0, [pi]                ; xmm0 = pi
    mulsd xmm0, xmm1
    mulsd xmm0, xmm1                ; xmm0 = pi * r * r
    ccallf printf, {fmt_area}, {RADIUS, xmm0}

    ; hypotenuse of two integers: sqrt(a*a + b*b)
    mov r12, 3
    mov r13, 4
    cvtsi2sd xmm0, r12              ; int -> double
    mulsd xmm0, xmm0
    cvtsi2sd xmm1, r13
    mulsd xmm1, xmm1
    addsd xmm0, xmm1                ; xmm0 = 25.0
    ccallf sqrt, {}, {xmm0}         ; result in xmm0
    ccallf printf, {fmt_hyp, r12, r13}, {xmm0}

    ; back to an integer: truncate toward zero
    mov rax, __?float64?__(-7.9)
    movq xmm0, rax
    cvttsd2si rbx, xmm0
    ccall printf, fmt_int, rbx
    xor eax, eax
cret
```

```text
area of a circle with radius 2.50 = 19.6350
hypotenuse of 3 and 4 = 5.000000
cvttsd2si(-7.9) = -7
```

Points to notice:

- `printf`'s `%d` reads a 32-bit `int` and `%ld` a 64-bit `long`. `%f` always takes a `double` (C promotes `float` to `double` for variadic functions).
- The second `printf` gets `fmt_hyp, r12, r13` in `rdi`, `rsi`, `rdx` and the double in `xmm0`: integer and floating-point arguments are numbered separately.
- `RADIUS` is used twice: as `__?float64?__(RADIUS)` for `mov`, and directly inside `ccallf`'s double group, which applies `__?float64?__` itself.

## Common mistakes

| Mistake | Result |
|---|---|
| `ccallf f, {}, {3}` | `error: expecting floating-point number`. Write `3.0`. |
| `ccallf f, {}, {[x]}` | the same error: memory needs `qword`. Write `qword [x]`. |
| `ccallf f, {}, {x}` with `x: dq 1.5` | `error: ccallf: double argument x must be a literal with a decimal point, an xmm register or qword [memory]`. A bare label is an address, not a double. Write `qword [x]`. |
| a `double` passed with `ccall` | it goes into an integer register; C reads garbage from `xmm0` |
| keeping a double in `xmm8` across `ccall` | C may overwrite it; store it in memory |
| `cvtsi2sd xmm0, [n]` | NASM 3.01 picks `dword` without warning. Write `cvtsi2sd xmm0, qword [n]`. |
| `jg` after `ucomisd` | wrong flags; use `ja` |
| `jb`/`jbe`/`je` after `ucomisd` with a NaN | taken (unordered sets CF and ZF); check `jp` first or compare the other way round and use `ja`/`jae` |
| `.if xmm0 < xmm1` | the integer operators do not take `xmm` registers; use `f<` |
| float (32-bit) data loaded with `movsd` | garbage; use `movss` + `cvtss2sd` |

## See also
- [[ccallf]], [[ccall]]
- [[Registers and Calling Conventions]]
- [[Recipe - Drawing with Cairo]]
- [[Recipe - Call Any C Function]]
- [[Troubleshooting#expecting floating-point number]]
