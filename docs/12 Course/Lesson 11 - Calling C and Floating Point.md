---
tags: [course, lesson]
---
# Lesson 11 - Calling C and Floating Point

**Goal:** call any function of the C library (and libraries built on it), compute with fractional numbers in the SSE registers, and let C call your code back.

**You need:** [[Lesson 06 - Functions and the Stack]] (the calling convention, procs), [[Lesson 08 - Text In, Text Out]].

The programs are in `course/11-c-and-floating-point/`.

## 1. Calling the C library

So far every program started at `_start` and talked to Linux directly. A program that defines **`main`** instead is linked against the C library: [[Building with nkbuild|nkbuild]] sees `global main` and links with `gcc`. The C startup code runs first, then calls `main`, and returning from `main` ends the program through C's `exit` (which also flushes C's output buffers). See [[Program Entry - _start vs main]].

A C function is called like any proc: arguments in `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, result in `rax`. [[invoke]] (the same macro as [[ccall]]) loads those registers, aligns the stack to 16 bytes as C requires, and sets `al = 0` for functions like `printf` that take a variable number of arguments. Declare each function with `extern`:

```nasm
; libc.asm - lesson 11: calling the C library
; A program that defines main is linked with libc (nkbuild sees it) and can
; call any C function with ccall: arguments in rdi, rsi, rdx, rcx, r8, r9.

%include "proc.inc"
%include "fmt.inc"

extern printf, puts, toupper, atoi, fflush
; (not strlen: nasmkit has a macro of that name, which would take over the
;  name in this file; to call C's strlen, leave io.inc/fmt.inc out)

section .text
global main

proc main
    uses rbx
    invoke puts, "puts adds a newline by itself"
    invoke toupper, 'q'                 ; int toupper(int): rax = 'Q'
    ; C does not turn \n into a newline at run time - the C compiler does
    ; that. In NASM only `backquoted` strings know \n, so use them for C:
    invoke printf, `toupper of q is %c\n`, rax
    invoke atoi, "  -1234xyz"           ; C's own number parsing
    mov rbx, rax
    invoke printf, `atoi of '  -1234xyz' is %d\n`, rbx
    ; printf collects output in a buffer; print (nasmkit) writes at once.
    ; Mixing them, flush C's buffer first or the order gets mixed up when
    ; the output goes to a pipe or a file:
    invoke fflush, 0
    print "nasmkit's print, after fflush\n"
    return 0                            ; returning from main flushes too
endproc
```

```text
puts adds a newline by itself
toupper of q is Q
atoi of '  -1234xyz' is -1234
nasmkit's print, after fflush
```

Three traps hide in this short program:

- **`\n` in C strings.** In C source, the *compiler* turns `\n` into a newline byte; `printf` never sees a backslash. In NASM only **backquoted** strings (`` `...\n` ``) translate escapes. With "double quotes" printf would print a backslash and an `n`. (nasmkit's own [[print]] translates them itself, which is why it accepts either.)
- **Name clashes.** nasmkit defines macros such as `strlen` and `print`. A C function of the same name cannot be called under that name in a file that includes the macro.
- **Two output buffers.** `printf` collects text and writes it later; [[print]] writes at once. Mixed, the lines can come out of order when the output is a file or pipe, so call `fflush(0)` before switching.

[[Recipe - Call Any C Function]] covers structures, callbacks and more arguments.

## 2. Doubles: the SSE registers

Fractional numbers (IEEE 754 **doubles**, 64 bits) live in the 16 registers `xmm0`–`xmm15` and have their own instructions: `movsd` loads and stores, `addsd`, `subsd`, `mulsd`, `divsd`, `sqrtsd` compute, [[CVTSI2SD]] turns an integer into a double and `cvttsd2si` a double into an integer (truncating towards zero). The whole picture is in [[Doubles and SSE Registers]].

```nasm
; doubles.asm - lesson 11: arithmetic and comparisons with doubles

%include "proc.inc"
%include "fmt.inc"

section .data
a:      dq 7.5
b:      dq 2.0
zero:   dq 0.0

section .bss
nan:    resq 1

section .text
global _start

_start:
    movsd xmm0, [a]                     ; xmm0 = 7.5
    movsd xmm1, xmm0
    addsd xmm1, [b]                     ; 9.5
    movsd xmm2, xmm0
    mulsd xmm2, [b]                     ; 15.0
    movsd xmm3, xmm0
    divsd xmm3, [b]                     ; 3.75
    sqrtsd xmm4, xmm0                   ; 2.7386...
    movq rax, xmm1
    movq rbx, xmm2
    movq r12, xmm3
    movq r13, xmm4
    print "a+b = %f  a*b = %f  a/b = %f  sqrt(a) = %f\n", rax, rbx, r12, r13

    ; integer <-> double
    mov rax, 22
    cvtsi2sd xmm5, rax                  ; 22.0
    divsd xmm5, [b]                     ; 11.0
    mulsd xmm5, [a]                     ; 82.5
    cvttsd2si rbx, xmm5                 ; 82: truncated toward zero
    movq rax, xmm5
    print "22 / 2 * 7.5 = %f, as an integer %d\n", rax, rbx

    ; comparisons: f< f<= f> f>= f== f!=
    movsd xmm0, [a]
    .if xmm0 f> qword [b]
        print "a > b\n"
    .endif
    ; 0.0 / 0.0 is NaN (not a number): every comparison with it is false
    movsd xmm6, [zero]
    divsd xmm6, [zero]
    movsd [nan], xmm6                   ; keep it: print may change xmm registers
    movq rax, xmm6
    print "0/0 = %f\n", rax
    movsd xmm6, [nan]
    .if xmm6 f== xmm6
        print "NaN == NaN\n"
    .else
        print "NaN is not even equal to itself\n"
    .endif
    movsd xmm6, [nan]
    .if xmm6 f!= xmm6
        print "NaN != NaN is true\n"
    .endif
    sys_exit 0
```

```text
a+b = 9.500000  a*b = 15.000000  a/b = 3.750000  sqrt(a) = 2.738613
22 / 2 * 7.5 = 82.500000, as an integer 82
a > b
0/0 = -nan
NaN is not even equal to itself
NaN != NaN is true
```

- `dq 7.5` stores the 64-bit double pattern: NASM understands the decimal point ([[Floating-point Constants]]).
- [[print]]'s `%f` takes the **bits** of a double in an integer register or memory: `movq rax, xmm1` copies them over unchanged.
- The `f` comparisons of [[if|.if]] (`f<`, `f<=`, `f>`, `f>=`, `f==`, `f!=`) take an xmm register on the left and an xmm register or `qword [...]` on the right.
- NaN ("not a number", the result of 0/0) is unequal to everything, itself included: every comparison with it is false except `f!=`. A NaN check is therefore `.if xmm0 f!= xmm0`.

## 3. The maths library

`sqrt`, `sin`, `pow`, `log` and the rest are in libm; the line `; nk-libs: -lm` in the source tells nkbuild to link it. They take and return doubles in `xmm0`, `xmm1`…, which [[ccallf]] handles: `ccallf FUNC, {integer args}, {double args}`.

```nasm
; math.asm - lesson 11: libm functions take and return doubles in xmm0
; nk-libs: -lm

%include "proc.inc"
%include "fmt.inc"

extern sqrt, sin

section .data
step:   dq 0.5

section .text
global main

proc main
    uses rbx
    local x, r1
    print "%6s %10s %10s\n", "x", "sqrt(x)", "sin(x)"
    xorpd xmm0, xmm0
    movsd [x], xmm0
    xor ebx, ebx
    .while rbx < 9
        ccallf sqrt, {}, {qword [x]}    ; double sqrt(double): result in xmm0
        movsd [r1], xmm0
        ccallf sin, {}, {qword [x]}
        movq rax, xmm0                  ; print takes the bits of a double
        print "%6.2f %10.6f %10.6f\n", qword [x], qword [r1], rax
        movsd xmm0, [x]
        addsd xmm0, [step]
        movsd [x], xmm0
        inc rbx
    .endw
    return 0
endproc
```

```text
     x    sqrt(x)     sin(x)
  0.00   0.000000   0.000000
  0.50   0.707107   0.479426
  1.00   1.000000   0.841471
  1.50   1.224745   0.997495
  2.00   1.414214   0.909297
  2.50   1.581139   0.598472
  3.00   1.732051   0.141120
  3.50   1.870829  -0.350783
  4.00   2.000000  -0.756802
```

The result of the first call is saved to `[r1]` before the second: **a C function may change every xmm register**, so nothing in them survives a call. `local x, r1` reserves two 8-byte slots on the stack ([[proc]]).

## Exercises

1. **Quadratic equations.** Read lines with three numbers a, b, c (any form C's `strtod` reads: `2`, `-4.5`, `1e3`) and print the real roots of ax² + bx + c = 0, or say there are none, or that a = 0 makes it no quadratic, or that the line does not hold three numbers.
2. **Compound interest.** Print a table of 1000.00 growing at 5 % a year for 15 years: year, balance, the interest earned that year. Then say in which year the money had doubled.
3. **qsort.** Sort an array of doubles with the C library's `qsort`, giving it a comparison function written as a proc.

## Solutions

### 1. Quadratic equations

```nasm
; sol1_quadratic.asm - lesson 11, exercise 1: solve a x^2 + b x + c = 0
; Each input line holds a, b, c (any numbers C's strtod reads: 1, -3.5, 2e3).
; nk-libs: -lm

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

extern strtod

section .data
two:    dq 2.0
four:   dq 4.0

section .bss
rd:     resb NkReader_size
line:   resb 256
cursor: resq 1
end:    resq 1                          ; strtod tells where it stopped
coef:   resq 3                          ; a, b, c

section .text
global main

; parse3() -> rax = 1 if line[] holds three numbers (stored in coef)
proc parse3
    uses rbx, r12
    lea r12, [line]
    xor ebx, ebx
    .while rbx < 3
        invoke strtod, r12, end         ; xmm0 = the number
        .if qword [end] == r12          ; nothing read
            return 0
        .endif
        movsd [coef + rbx*8], xmm0
        mov r12, [end]
        inc rbx
    .endw
    return 1
endproc

proc solve
    local d, x1, x2
    movsd xmm0, [coef]                  ; a
    xorpd xmm1, xmm1
    .if xmm0 f== xmm1
        print "a is 0: not a quadratic equation\n"
        return 0
    .endif
    ; d = b*b - 4*a*c
    movsd xmm2, [coef + 8]
    mulsd xmm2, xmm2
    movsd xmm3, [four]
    mulsd xmm3, [coef]
    mulsd xmm3, [coef + 16]
    subsd xmm2, xmm3
    movsd [d], xmm2
    xorpd xmm1, xmm1
    .if xmm2 f< xmm1
        movq rax, xmm2
        print "no real roots (discriminant %f)\n", rax
        return 0
    .endif
    sqrtsd xmm2, xmm2                   ; sqrt(d)
    movsd xmm4, [two]
    mulsd xmm4, [coef]                  ; 2a
    xorpd xmm5, xmm5
    subsd xmm5, [coef + 8]              ; -b
    movsd xmm6, xmm5
    addsd xmm6, xmm2
    divsd xmm6, xmm4                    ; (-b + sqrt d) / 2a
    movsd [x1], xmm6
    subsd xmm5, xmm2
    divsd xmm5, xmm4                    ; (-b - sqrt d) / 2a
    movsd [x2], xmm5
    movsd xmm0, [d]
    xorpd xmm1, xmm1
    .if xmm0 f== xmm1
        print "one root: %f\n", qword [x1]
    .else
        print "roots: %f and %f\n", qword [x1], qword [x2]
    .endif
endproc

proc main
    uses rbx
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        invoke parse3
        .if rax
            print "%s: ", line
            invoke solve
        .else
            print "%s: need three numbers\n", line
        .endif
    .endw
    return 0
endproc
```

Input:

```text
1 -3 2
1 2 1
1 0 1
2 -4.5 -5
0 3 4
1 two 3
```

```text
1 -3 2: roots: 2.000000 and 1.000000
1 2 1: one root: -1.000000
1 0 1: no real roots (discriminant -4.000000)
2 -4.5 -5: roots: 3.065522 and -0.815522
0 3 4: a is 0: not a quadratic equation
1 two 3: need three numbers
```

`strtod(text, &end)` returns the number in `xmm0` and stores where it stopped in `end`; if `end` did not move, there was no number. (Check: 2x² − 4.5x − 5 has the roots (4.5 ± √60.25) / 4 = (4.5 ± 7.762) / 4.) Comparing a double with exactly 0 is fine here because the inputs are typed in; after long calculations, compare with a small tolerance instead.

### 2. Compound interest

```nasm
; sol2_interest.asm - lesson 11, exercise 2: money growing at 5% a year
; Doubles all the way; the table shows each year's balance and interest.

%include "proc.inc"
%include "fmt.inc"

section .data
balance: dq 1000.0
rate:    dq 0.05
double_at: dq 2000.0

section .text
global _start

_start:
    print "%4s %12s %10s\n", "year", "balance", "interest"
    mov rbx, 1
    xor r12d, r12d                      ; the year it doubled
    .while rbx <= 15
        movsd xmm0, [balance]
        movsd xmm1, xmm0
        mulsd xmm1, [rate]              ; this year's interest
        addsd xmm0, xmm1
        movsd [balance], xmm0
        movq rax, xmm1
        print "%4d %12.2f %10.2f\n", rbx, qword [balance], rax
        movsd xmm0, [balance]
        .if r12 == 0 && xmm0 f>= qword [double_at]
            mov r12, rbx
        .endif
        inc rbx
    .endw
    print "the money doubled in year %d\n", r12
    sys_exit 0
```

```text
year      balance   interest
   1      1050.00      50.00
   2      1102.50      52.50
   3      1157.62      55.12
   4      1215.51      57.88
   5      1276.28      60.78
   6      1340.10      63.81
   7      1407.10      67.00
   8      1477.46      70.36
   9      1551.33      73.87
  10      1628.89      77.57
  11      1710.34      81.44
  12      1795.86      85.52
  13      1885.65      89.79
  14      1979.93      94.28
  15      2078.93      99.00
the money doubled in year 15
```

`%12.2f` rounds to cents for the display only; the balance keeps every digit. The doubling test joins an integer test and a double test with `&&`: each side can be its own kind of comparison. (Continuous growth would double after ln 2 / ln 1.05 ≈ 14.2 years; with interest added once a year, the balance first passes 2000 at the end of year 15.)

### 3. qsort

```nasm
; sol3_qsort.asm - lesson 11, exercise 3: sort doubles with libc's qsort
; qsort calls back into our proc to compare two elements: a proc follows
; the C calling convention, so C can call it.

%include "proc.inc"
%include "fmt.inc"

extern qsort

section .data
values: dq 3.5, -1.25, 100.0, 0.0, 2.75, -40.5, 3.25, 1e-3
count   equ ($ - values) / 8

section .text
global main

; int compare(const double *a, const double *b): -1, 0 or 1
proc compare, pa, pb
    mov rax, [pa]
    movsd xmm0, [rax]
    mov rax, [pb]
    movsd xmm1, [rax]
    .if xmm0 f< xmm1
        return -1
    .elseif xmm0 f> xmm1
        return 1
    .endif
    return 0
endproc

proc show
    uses rbx
    xor ebx, ebx
    .while rbx < count
        print " %.3f", qword [values + rbx*8]
        inc rbx
    .endw
    print "\n"
endproc

proc main
    print "before:"
    invoke show
    invoke qsort, values, count, 8, compare
    print "after: "
    invoke show
    return 0
endproc
```

```text
before: 3.500 -1.250 100.000 0.000 2.750 -40.500 3.250 0.001
after:  -40.500 -1.250 0.000 0.001 2.750 3.250 3.500 100.000
```

`qsort(array, count, size, compare)` calls `compare` with the **addresses** of two elements and wants a negative, zero or positive int back. A [[proc]] follows the C calling convention, so its address can be handed to C directly. It must keep `rbx`, `rbp` and `r12`–`r15` as C expects: `uses` does that whenever a proc needs them. Subtracting the two doubles and converting to int would be wrong: 0.001 − 0.0 truncates to 0, "equal".

## Going further

- [[Doubles and SSE Registers]], [[Scalar Floating-Point Arithmetic]], [[Packed Floating-Point Arithmetic]]: the instruction set, including four doubles at once.
- [[ccall.inc]] and [[Recipe - Call Any C Function]].
- [[gtk.inc]] and [[Application - breakout]]: GUI and graphics libraries are called the same way.

Next: [[Lesson 12 - A Game with SDL2]]
