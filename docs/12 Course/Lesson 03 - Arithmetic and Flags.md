---
tags: [course, lesson]
---
# Lesson 03 - Arithmetic and Flags

**Goal:** add, subtract, multiply and divide; know when a number is signed or unsigned; see the flags that every arithmetic instruction sets. And learn the trap that catches everyone.

**You need:** [[Lesson 02 - Data and Memory]].

## 1. The four operations

```nasm
; ex_arith.asm - the four basic operations
%include "io.inc"

section .text
global _start

_start:
    mov rax, 17
    add rax, 25                 ; rax = 42
    mov rbx, rax                ; keep it in rbx: print_lit changes rax
    print_lit "17 + 25 = "
    print_udec rbx
    print_nl

    mov rax, 100
    sub rax, 58                 ; rax = 42
    mov rbx, rax
    print_lit "100 - 58 = "
    print_udec rbx
    print_nl

    mov rax, 6
    imul rax, rax, 7            ; rax = rax * 7 = 42
    mov rbx, rax
    print_lit "6 * 7 = "
    print_udec rbx
    print_nl

    mov rax, 100                ; div divides rdx:rax (128 bits) by the operand
    xor edx, edx                ; so the high half must be 0 first
    mov rcx, 7
    div rcx                     ; rax = quotient 14, rdx = remainder 2
    mov rbx, rax                ; save both: printing changes rax and rdx
    mov r12, rdx
    print_lit "100 / 7 = "
    print_udec rbx
    print_lit " remainder "
    print_udec r12
    print_nl
    sys_exit 0
```

```text
17 + 25 = 42
100 - 58 = 42
6 * 7 = 42
100 / 7 = 14 remainder 2
```

- [[ADD]] and [[SUB]]: `add rax, 25` means `rax = rax + 25`. The first operand is also the destination.
- [[IMUL]] has a three-operand form: `imul rax, rax, 7` is `rax = rax * 7`.
- [[DIV]] is special. It divides the 128-bit number in `rdx:rax` by its operand, leaving the quotient in `rax` and the remainder in `rdx`. So `rdx` must be set first (to 0 for unsigned division). Dividing by 0 stops the program with `SIGFPE`.

## 2. The trap: printing changes registers

Look at the `mov rbx, rax` lines above. Without them:

```nasm
; trap_clobber.asm - THE classic mistake: printing changes rax
;   print_lit is a write system call; its result (the number of bytes
;   written) comes back in rax, replacing your value.
%include "io.inc"

section .text
global _start

_start:
    mov rax, 6
    imul rax, rax, 7            ; rax = 42
    print_lit "6 * 7 = "        ; ... and now rax = 8, the bytes written
    print_udec rax              ; WRONG: prints 8
    print_nl

    mov rax, 6
    imul rax, rax, 7
    mov rbx, rax                ; right: keep it where printing cannot reach
    print_lit "6 * 7 = "
    print_udec rbx              ; prints 42
    print_nl
    sys_exit 0
```

```text
6 * 7 = 8
6 * 7 = 42
```

[[print_lit]] is a `write` system call, and a system call returns its result in `rax`: here 8, the number of bytes written. Every macro that does work (printing, files, strings) is allowed to change `rax`, `rcx`, `rdx`, `rsi`, `rdi` and `r8`–`r11`. **Keep values you still need in `rbx`, `r12`–`r15`, or memory.** [[Clobbered Registers]] has the full table; it is the most common bug in this course.

You do not have to find this bug by hand: `nkbuild` runs [[nklint]] on every source it assembles, and it points at the line:

```text
trap_clobber.asm:13: warning: rax is read here, but `print_lit` on line 12 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
```

In Lite XL the line gets a yellow wavy underline (F4 jumps to it), even before you save: the editor runs nklint while you type ([[Lite XL - Live Lint]]). In a terminal, `nk lint trap_clobber.asm` checks a file without building it. nklint knows what every macro of the kit changes and what it returns, and it follows `.if` branches and loops. It also checks sizes (a field of a structure or a data label written or read with the wrong size, which lesson 9 shows) and a few rarer mistakes, all listed in its note.

## 3. Signed and unsigned

A register holds 64 bits; whether they mean a signed or unsigned number is up to the instructions you use.

```nasm
; ex_signed.asm - the same bits, read as unsigned or as signed
%include "io.inc"

section .text
global _start

_start:
    mov rbx, -7
    print_lit "-7 as unsigned: "
    print_udec rbx
    print_nl
    print_lit "-7 as signed:   "
    print_sdec rbx
    print_nl
    print_lit "-7 in hex:      "
    print_hex rbx
    print_nl

    mov rax, -7                 ; signed division needs idiv and cqo
    cqo                         ; rdx:rax = -7 sign-extended to 128 bits
    mov rcx, 2
    idiv rcx                    ; rax = -3, rdx = -1 (rounds toward zero)
    mov rbx, rax
    mov r12, rdx
    print_lit "-7 / 2 = "
    print_sdec rbx
    print_lit " remainder "
    print_sdec r12
    print_nl
    sys_exit 0
```

```text
-7 as unsigned: 18446744073709551609
-7 as signed:   -7
-7 in hex:      0xfffffffffffffff9
-7 / 2 = -3 remainder -1
```

-7 is stored in **two's complement**: all bits flipped of 6, which is a huge number when read as unsigned. [[print_udec]] and [[print_sdec]] read the same bits two ways. Signed division uses [[IDIV]] and needs `rdx` filled with copies of the sign bit, which [[CQO]] does. It rounds toward zero, like C.

## 4. The flags

After arithmetic, the CPU records facts about the result in the **flags** ([[Flags Register]]): ZF (zero), CF (carry: unsigned overflow), OF (overflow: signed overflow), SF (sign). [[SETcc]] turns one into a 0/1 byte:

```nasm
; ex_flags.asm - carry and overflow, made visible with setc / seto
%include "io.inc"

section .text
global _start

_start:
    mov al, 200
    add al, 100                 ; 300 does not fit in 8 bits: carry
    setc bl                     ; bl = 1 if the carry flag is set
    movzx r12d, al              ; the 8-bit result, in a register print keeps
    movzx ebx, bl
    print_lit "200 + 100 in 8 bits = "
    print_udec r12
    print_lit "  carry = "
    print_udec rbx
    print_nl

    mov al, 100
    add al, 100                 ; 200 is fine unsigned, but -56 signed: overflow
    seto bl                     ; bl = 1 if the overflow flag is set
    movsx r12, al               ; read the result as signed
    movzx ebx, bl
    print_lit "100 + 100 as signed 8-bit = "
    print_sdec r12
    print_lit "  overflow = "
    print_udec rbx
    print_nl

    mov rax, 5
    sub rax, 5                  ; result 0: the zero flag
    setz bl
    movzx ebx, bl
    print_lit "5 - 5: zero flag = "
    print_udec rbx
    print_nl
    sys_exit 0
```

```text
200 + 100 in 8 bits = 44  carry = 1
100 + 100 as signed 8-bit = -56  overflow = 1
5 - 5: zero flag = 1
```

200 + 100 = 300 needs 9 bits; an 8-bit register keeps 300 − 256 = 44 and sets the carry. 100 + 100 = 200 fits as unsigned, but as a signed byte (−128 … 127) it wrapped to −56: overflow. Lesson 4 uses exactly these flags to make decisions.

## 5. A real calculation

Integer formulas need care with order: multiply before dividing, or precision is lost.

```nasm
; ex_convert.asm - Celsius to Fahrenheit with integers: F = C * 9 / 5 + 32
%include "io.inc"

section .text
global _start

; the same few lines for several values (a macro, so no loop is needed yet)
%macro show 1
    mov rax, %1
    imul rax, rax, 9
    cqo                         ; sign-extend for idiv: C can be negative
    mov rcx, 5
    idiv rcx
    add rax, 32
    mov rbx, rax
    print_sdec %1
    print_lit " C = "
    print_sdec rbx
    print_lit " F", 10
%endmacro

_start:
    show -40
    show 0
    show 37
    show 100
    sys_exit 0
```

```text
-40 C = -40 F
0 C = 32 F
37 C = 98 F
100 C = 212 F
```

`show` is a small NASM macro ([[Multi-line Macros]]): the same instructions repeated for each value, so no loop is needed yet. 37 °C gives 98, not 98.6: integer division drops the fraction.

## Exercises

1. Turn 100000 seconds into hours, minutes and seconds.
2. Print the average of 17, 42 and 8, with the remainder.
3. Multiply 3e9 by 1000 and 3e9 by 4e9; show whether each overflowed 64 bits (signed).
4. Compute the absolute value of a number without any jump. Hint: [[CQO]] makes `rdx` 0 or −1 (all ones) from the sign of `rax`.

## Solutions

**1.** Two divisions, each remainder fed into the next. Results go to `rbx`, `r12`, `r13` before printing.

```nasm
; sol1.asm - exercise 1: 100000 seconds as hours, minutes, seconds
%include "io.inc"

section .text
global _start

_start:
    mov rax, 100000
    xor edx, edx
    mov rcx, 3600
    div rcx                     ; rax = hours, rdx = seconds left
    mov rbx, rax                ; hours
    mov rax, rdx
    xor edx, edx
    mov rcx, 60
    div rcx                     ; rax = minutes, rdx = seconds
    mov r12, rax                ; minutes
    mov r13, rdx                ; seconds
    print_udec rbx
    print_lit " h "
    print_udec r12
    print_lit " min "
    print_udec r13
    print_lit " s", 10
    sys_exit 0
```

```text
27 h 46 min 40 s
```

**2.**

```nasm
; sol2.asm - exercise 2: the average of three numbers, with its remainder
%include "io.inc"

section .text
global _start

_start:
    mov rax, 17
    add rax, 42
    add rax, 8                  ; sum = 67
    xor edx, edx
    mov rcx, 3
    div rcx                     ; 67 / 3 = 22 remainder 1
    mov rbx, rax                ; keep both results out of print's way
    mov r12, rdx
    print_lit "average: "
    print_udec rbx
    print_lit " remainder "
    print_udec r12
    print_nl
    sys_exit 0
```

```text
average: 22 remainder 1
```

**3.** [[IMUL]] sets OF when the full product does not fit in the destination.

```nasm
; sol3.asm - exercise 3: does a multiplication overflow 64 bits?
%include "io.inc"

section .text
global _start

_start:
    mov rax, 3000000000         ; 3e9
    imul rax, rax, 1000         ; 3e12: fits
    seto bl
    movzx ebx, bl
    print_lit "3e9 * 1000:   overflow = "
    print_udec rbx
    print_nl
    mov rax, 3000000000
    mov rcx, 4000000000
    imul rax, rcx               ; 1.2e19 > 9.2e18: does not fit signed
    seto bl
    movzx ebx, bl
    print_lit "3e9 * 4e9:    overflow = "
    print_udec rbx
    print_nl
    sys_exit 0
```

```text
3e9 * 1000:   overflow = 0
3e9 * 4e9:    overflow = 1
```

**4.** With `s` = 0 or −1: `(x xor s) − s` is `x` when `s` = 0, and `(not x) + 1 = −x` when `s` = −1.

```nasm
; sol4.asm - exercise 4: absolute value without a jump
;   cqo copies the sign bit of rax into all of rdx (0 or -1);
;   (x xor s) - s  is x when s = 0 and -x when s = -1
%include "io.inc"

section .text
global _start

%macro abs_of 1
    mov rax, %1
    cqo                         ; rdx = 0 or -1
    xor rax, rdx
    sub rax, rdx
    mov rbx, rax
    print_lit "|"
    print_sdec %1
    print_lit "| = "
    print_sdec rbx
    print_nl
%endmacro

_start:
    abs_of -25
    abs_of 25
    abs_of 0
    sys_exit 0
```

```text
|-25| = 25
|25| = 25
|0| = 0
```

## Going further
- [[ADD]], [[SUB]], [[IMUL]], [[DIV]], [[IDIV]], [[NEG]]
- [[Flags Register]] and [[Condition Codes]]
- [[Operand Sizes and Zero Extension]]: what happens to the upper bits
- [[Clobbered Registers]]

Next: [[Lesson 04 - Decisions and Loops]]
