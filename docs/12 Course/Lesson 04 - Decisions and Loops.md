---
tags: [course, lesson]
---
# Lesson 04 - Decisions and Loops

**Goal:** make the program choose and repeat, first with compare-and-jump (what the CPU really does), then with nasmkit's `.if` and `.while`. And watch a loop run in the debugger.

**You need:** [[Lesson 03 - Arithmetic and Flags]] (the flags).

## 1. Compare, then jump

Assembly has no `if` or `while`. It has:

- [[CMP]] `a, b`: computes `a − b` only to set the flags, and throws the result away
- [[JMP]] `label`: always jump
- [[Jcc]] `label`: jump only if a condition on the flags holds. `je` (equal), `jne`, `jb`/`jbe`/`ja`/`jae` (**unsigned** below/above), `jl`/`jle`/`jg`/`jge` (**signed** less/greater), see [[Condition Codes]]

A loop is a jump backwards:

```nasm
; count_raw.asm - a loop written by hand: count from 1 to 5
%include "io.inc"

section .text
global _start

_start:
    mov rbx, 1              ; the counter (rbx survives print calls)
again:
    print_udec rbx
    print_nl
    inc rbx                 ; rbx = rbx + 1
    cmp rbx, 5              ; compare: sets the flags as rbx - 5 would
    jbe again               ; jump if below or equal (unsigned <=)
    print_lit "done", 10
    sys_exit 0
```

```text
1
2
3
4
5
done
```

## 2. Watching it in gdb

Build with `nkbuild` (debug information is always included) and step through the loop with gdb ([[Debugging with edb and gdb]]); `nk debug count_raw.asm` builds and starts gdb in one command. In Lite XL: put the cursor on line 10, press F8 (breakpoint), then Shift+F9 for gdb in a terminal, or Ctrl+Shift+F9 to step through it in the editor itself, with the registers in a panel ([[Lesson 15 - The Everyday Loop]]). Here is the same thing as a recorded session (`tty /dev/null` hides the program's own output):

```sh
gdb -q -ex 'tty /dev/null' -ex 'break count_raw.asm:10' -ex run ./build/count_raw
```

```text
Breakpoint 1 at 0x401005: file /home/you/nasmkit/course/04-decisions-and-loops/count_raw.asm, line 10.

Breakpoint 1, again () at /home/you/nasmkit/course/04-decisions-and-loops/count_raw.asm:10
10	    print_udec rbx
rbx            0x1                 1
11	    print_nl
12	    inc rbx                 ; rbx = rbx + 1
13	    cmp rbx, 5              ; compare: sets the flags as rbx - 5 would
rbx            0x2                 2
14	    jbe again               ; jump if below or equal (unsigned <=)
eflags         0x293               [ CF AF SF IF ]

Breakpoint 1, again () at /home/you/nasmkit/course/04-decisions-and-loops/count_raw.asm:10
10	    print_udec rbx
rbx            0x2                 2
```

What it shows: at the breakpoint `rbx` is 1. `next` runs one source line (a whole macro counts as one line). After `inc rbx` and `cmp rbx, 5`, `rbx` is 2, and the flags read `CF` and `SF`: 2 − 5 needed a borrow (unsigned: below) and is negative. `jbe` ("below or equal") therefore jumps back, and the breakpoint hits again with `rbx` = 2.

Useful commands: `info registers rbx`, `p $rbx`, `x/s &label` (memory as text), `x/4gx $rsp` (four qwords from the stack), `continue`, `quit`.

## 3. More than one way out: FizzBuzz

Print 1 to 15, but "Fizz" for multiples of 3, "Buzz" for 5, "FizzBuzz" for both. [[TEST]] `rdx, rdx` sets ZF when `rdx` is 0 (like `cmp rdx, 0`, shorter).

```nasm
; fizzbuzz_raw.asm - decisions with cmp and conditional jumps
%include "io.inc"

section .text
global _start

_start:
    mov rbx, 1
next:
    ; remainder by 15, 3 and 5: div leaves it in rdx
    mov rax, rbx
    xor edx, edx
    mov rcx, 15
    div rcx
    test rdx, rdx           ; rdx == 0 ?
    jz fizzbuzz
    mov rax, rbx
    xor edx, edx
    mov rcx, 3
    div rcx
    test rdx, rdx
    jz fizz
    mov rax, rbx
    xor edx, edx
    mov rcx, 5
    div rcx
    test rdx, rdx
    jz buzz
    print_udec rbx
    jmp after
fizzbuzz:
    print_lit "FizzBuzz"
    jmp after
fizz:
    print_lit "Fizz"
    jmp after
buzz:
    print_lit "Buzz"
after:
    print_nl
    inc rbx
    cmp rbx, 15
    jbe next
    sys_exit 0
```

```text
1
2
Fizz
4
Buzz
Fizz
7
8
Fizz
Buzz
11
Fizz
13
14
FizzBuzz
```

It works, but the shape of the logic is hidden in labels. nasmkit's [[if|.if]] / [[elseif|.elseif]] / [[else|.else]] and [[while|.while]] produce the same compare-and-jump code from a readable layout (and `remainder` is a small function; lesson 6 explains [[proc]]):

```nasm
; fizzbuzz.asm - the same with nasmkit's .while and .if
%include "proc.inc"

section .text
global _start

; remainder(a, b) -> rax = a mod b
proc remainder, a, b
    mov rax, [a]
    xor edx, edx
    div qword [b]
    mov rax, rdx
endproc

_start:
    mov rbx, 1
    .while rbx u<= 15
        invoke remainder, rbx, 15
        .if rax == 0
            print_lit "FizzBuzz"
        .else
            invoke remainder, rbx, 3
            mov r12, rax
            invoke remainder, rbx, 5
            .if r12 == 0
                print_lit "Fizz"
            .elseif rax == 0
                print_lit "Buzz"
            .else
                print_udec rbx
            .endif
        .endif
        print_nl
        inc rbx
    .endw
    sys_exit 0
```

```text
1
2
Fizz
4
Buzz
Fizz
7
8
Fizz
Buzz
11
Fizz
13
14
FizzBuzz
```

Each condition becomes one `cmp` (or `test`) and one conditional jump: nothing else is hidden. Comparisons are **signed** with `<`, `<=`, `>`, `>=` and **unsigned** with `u<`, `u<=`, `u>`, `u>=` (counters and sizes are unsigned). Spaces around the operator are required. The [[if]] note lists exactly which jump each one produces.

## Exercises

1. Print a 5×5 multiplication table, numbers right-aligned in 4 columns (`print "%4d", rax`, see [[print]]).
2. Print the sum of 1 to 100, and the sum of the even numbers only.
3. The Collatz sequence: from n, go to n/2 if n is even, else to 3n+1. Count the steps from 27 to 1 and find the largest value on the way.
4. Print the prime numbers below 50, by trial division.

## Solutions

**1.** Two nested loops; `rbx` and `r12` survive `print`.

```nasm
; sol1.asm - exercise 1: a 5 x 5 multiplication table (nested loops)
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, 1                      ; row
    .while rbx u<= 5
        mov r12, 1                  ; column
        .while r12 u<= 5
            mov rax, rbx
            imul rax, r12
            print "%4d", rax
            inc r12
        .endw
        print_nl
        inc rbx
    .endw
    sys_exit 0
```

```text
   1   2   3   4   5
   2   4   6   8  10
   3   6   9  12  15
   4   8  12  16  20
   5  10  15  20  25
```

**2.** `test rcx, 1` checks the lowest bit: 0 for even numbers. `.if zero` tests the zero flag directly.

```nasm
; sol2.asm - exercise 2: the sum of 1..100, and of the even numbers only
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    xor ebx, ebx            ; sum of all
    xor r12d, r12d          ; sum of the even ones
    mov rcx, 1
    .while rcx u<= 100
        add rbx, rcx
        test rcx, 1         ; lowest bit 0 = even
        .if zero
            add r12, rcx
        .endif
        inc rcx
    .endw
    print "1 + 2 + ... + 100 = %d\neven numbers only = %d\n", rbx, r12
    sys_exit 0
```

```text
1 + 2 + ... + 100 = 5050
even numbers only = 2550
```

**3.** [[SHR]] by 1 halves; [[LEA]] computes `rbx + rbx*2 + 1` = 3n+1 in one instruction.

```nasm
; sol3.asm - exercise 3: Collatz steps from 27 down to 1
;   n even: n / 2; n odd: 3n + 1
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, 27             ; n
    xor r12d, r12d          ; steps
    xor r13d, r13d          ; largest value seen
    .while rbx != 1
        .if rbx u> r13
            mov r13, rbx
        .endif
        test rbx, 1
        .if zero
            shr rbx, 1      ; even: halve
        .else
            lea rbx, [rbx + rbx*2 + 1]  ; odd: 3n + 1 in one instruction
        .endif
        inc r12
    .endw
    print "27 reaches 1 after %d steps; the largest value is %d\n", r12, r13
    sys_exit 0
```

```text
27 reaches 1 after 111 steps; the largest value is 9232
```

**4.** `.while 1` loops until `.break`; a divisor larger than the square root can be skipped.

```nasm
; sol4.asm - exercise 4: the primes below 50, by trial division
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, 2                      ; candidate
    .while rbx u< 50
        mov r12, 2                  ; divisor
        mov r13, 1                  ; prime until proven otherwise
        .while 1
            mov rax, r12
            imul rax, r12
            .break rax u> rbx       ; only divisors up to the square root
            mov rax, rbx
            xor edx, edx
            div r12
            .if rdx == 0
                xor r13d, r13d
                .break
            .endif
            inc r12
        .endw
        .if r13
            print "%d ", rbx
        .endif
        inc rbx
    .endw
    print_nl
    sys_exit 0
```

```text
2 3 5 7 11 13 17 19 23 29 31 37 41 43 47 
```

## Going further
- [[CMP]], [[TEST]], [[Jcc]], [[SETcc]], [[CMOVcc]]
- [[Condition Codes]]: every condition and its signed/unsigned meaning
- [[if]], [[while]], [[repeat]], [[break]], [[continue]]
- [[Debugging with edb and gdb]]

Next: [[Lesson 05 - Arrays and Strings]]
