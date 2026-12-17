---
tags: [course, lesson]
---
# Lesson 06 - Functions and the Stack

**Goal:** understand the stack, write functions with `call` and `ret` that follow the C calling convention, then write them with `proc`. Recursion, and what to do when a program crashes.

**You need:** [[Lesson 05 - Arrays and Strings]].

## 1. The stack

The stack is memory that `rsp` points into. [[PUSH]] moves `rsp` down 8 bytes and stores a value there; [[POP]] loads the value at `rsp` and moves it back up. Last in, first out.

```nasm
; stack.asm - push and pop: last in, first out; rsp moves by 8
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, rsp                ; remember where the stack is
    push 10
    push 20
    push 30
    mov rax, rbx
    sub rax, rsp
    print "after 3 pushes rsp moved down %d bytes\n", rax
    pop r12                     ; 30: the last one pushed
    pop r13                     ; 20
    pop r14                     ; 10
    mov rax, rbx
    sub rax, rsp
    print "popped %d, %d, %d; rsp moved %d bytes\n", r12, r13, r14, rax
    sys_exit 0
```

```text
after 3 pushes rsp moved down 24 bytes
popped 30, 20, 10; rsp moved 0 bytes
```

## 2. call and ret

[[CALL]] pushes the address of the next instruction and jumps to the function; [[RET]] pops that address and jumps back. Everything else is agreement between caller and function, the **calling convention** used by Linux and C ([[Registers and Calling Conventions]]):

- arguments in `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`; the result in `rax`
- a function may change `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`
- it must give back `rbx`, `rbp`, `r12`–`r15` (and `rsp`) as it found them: save them with `push`, restore with `pop`

```nasm
; call_raw.asm - a function with call and ret, following the C convention:
;   argument in rdi, result in rax, rbx/rbp/r12-r15 must survive the call
%include "fmt.inc"

section .text
global _start

; square(x) -> rax = x * x
square:
    mov rax, rdi
    imul rax, rdi
    ret                         ; pop the return address and jump there

; sum_of_squares(a, b) -> rax = a*a + b*b
sum_of_squares:
    push rbx                    ; we use rbx, so save the caller's value
    push r12
    mov r12, rsi                ; b: rsi is not kept across calls
    call square                 ; rax = a*a   (rdi already holds a)
    mov rbx, rax
    mov rdi, r12
    call square                 ; rax = b*b
    add rax, rbx
    pop r12                     ; restore in reverse order
    pop rbx
    ret

_start:
    mov rdi, 3
    mov rsi, 4
    call sum_of_squares         ; push the return address, jump
    print "3*3 + 4*4 = %d\n", rax
    sys_exit 0
```

```text
3*3 + 4*4 = 25
```

`sum_of_squares` uses `rbx` and `r12` to keep values across its own calls, so it saves the caller's values first and restores them in reverse order. That is also why every lesson keeps values in `rbx`: the library functions behind the macros follow the same rules.

## 3. The same with proc

[[proc]] names the arguments and builds a **stack frame** for them; [[uses]] saves and restores registers; [[invoke]] loads arguments and calls ([[proc.inc]]):

```nasm
; call_proc.asm - the same with proc, uses and invoke
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc square, x
    mov rax, [x]
    imul rax, rax
endproc

proc sum_of_squares, a, b
    uses rbx
    invoke square, qword [a]
    mov rbx, rax
    invoke square, qword [b]
    add rax, rbx
endproc

_start:
    invoke sum_of_squares, 3, 4
    print "3*3 + 4*4 = %d\n", rax
    sys_exit 0
```

```text
3*3 + 4*4 = 25
```

Inside a proc, `x` stands for the address `rbp - 8`, where the first argument was saved, so `[x]` is the argument. The function is still an ordinary C-convention function: C could call it.

[[nklint]] (run by every build) knows this convention too: after a `call` or an `invoke`, `rax`, `rcx`, `rdx`, `rsi`, `rdi` and `r8`-`r11` may hold anything but the result, so reading one of them warns, as after a macro (lesson 3). That is why `sum_of_squares` keeps the first square in `rbx` (saved with `uses`), not in `rcx`. `rax` holds the result and may be read, unless the proc puts nothing there: for a proc of your own file that ends without setting `rax`, nklint warns about that too.

## 4. Recursion

Each call gets its own frame, so a function can call itself:

```nasm
; factorial.asm - recursion: every call gets its own stack frame
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc factorial, n
    .if qword [n] u<= 1
        return 1
    .endif
    mov rax, [n]
    dec rax
    invoke factorial, rax       ; (n-1)!
    imul rax, [n]               ; n * (n-1)!
endproc

_start:
    mov rbx, 1
    .while rbx u<= 20
        invoke factorial, rbx
        print "%2d! = %d\n", rbx, rax
        add rbx, 4
    .endw
    sys_exit 0
```

```text
 1! = 1
 5! = 120
 9! = 362880
13! = 6227020800
17! = 355687428096000
```

20! still fits in 64 bits; 21! would not.

## 5. When it crashes

Add [[crash_report]] (from `debug.inc`) once at the start, and a crash tells you where and through which calls it happened:

```nasm
; crash.asm - a deliberate bug, and the report crash_report prints
;   (no .expected file: the report shows addresses that change per run)
%include "proc.inc"
%include "debug.inc"

section .text
global _start

proc last_item, list, count
    mov rax, [count]
    dec rax
    mov rcx, [list]
    mov rax, [rcx + rax*8]      ; reads list[count-1]
endproc

proc run
    invoke last_item, 0, 3      ; BUG: no list at all (address 0)
endproc

_start:
    crash_report
    invoke run
    sys_exit 0
```

```text
$ ./build/crash

*** crash: SIGSEGV (invalid memory access) at address 0x10
  at crash.asm:13 in last_item
      13 |     mov rax, [rcx + rax*8]      ; reads list[count-1]
  called from crash.asm:17 in run
  called from crash.asm:22 in _start
registers:
  ...
Segmentation fault
```

(`nk run crash.asm` builds and runs it in one command.) After the report the shell prints `Segmentation fault` and the exit status is 139 (128 + signal 11): the report does not hide the crash, it explains it.

Address `0x10` is 0 + 2×8: the code read element 2 of a list at address 0. The chain of callers works because every proc keeps a frame (`rbp` points to the previous one). The new-program templates `cli`, `structured`, `server` and `worker` (and a new project) call `crash_report` for you ([[Starting a Program with nknew]]).

## Exercises

1. Write `max3(a, b, c)`.
2. Fibonacci: `fib_rec(n)` recursively and `fib_loop(n)` with a loop. Print fib(20) and fib(90).
3. Greatest common divisor, recursively (Euclid: gcd(a, b) = gcd(b, a mod b), gcd(a, 0) = a).
4. `power(base, exp)` in O(log exp) multiplications (square-and-multiply).

## Solutions

**1.** Signed comparisons against the arguments in memory.

```nasm
; sol1.asm - exercise 1: max3(a, b, c)
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc max3, a, b, c
    mov rax, [a]
    .if rax < [b]
        mov rax, [b]
    .endif
    .if rax < [c]
        mov rax, [c]
    .endif
endproc

_start:
    invoke max3, 4, 17, -2
    print "%d\n", rax
    invoke max3, -9, -3, -5
    print "%d\n", rax
    sys_exit 0
```

```text
17
-3
```

**2.** The recursive version keeps fib(n−1) in `rbx` across the second call, so it must declare `uses rbx`. The loop version needs no saved registers. (fib_rec(90) would take years: the recursion recomputes the same values.)

```nasm
; sol2.asm - exercise 2: Fibonacci, recursively and with a loop
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc fib_rec, n
    uses rbx
    .if qword [n] u< 2
        return [n]
    .endif
    mov rax, [n]
    dec rax
    invoke fib_rec, rax
    mov rbx, rax                ; fib(n-1), kept in rbx across the next call
    mov rax, [n]
    sub rax, 2
    invoke fib_rec, rax
    add rax, rbx
endproc

proc fib_loop, n
    xor eax, eax                ; fib(0)
    mov rdx, 1                  ; fib(1)
    mov rcx, [n]
    .while rcx u> 0
        lea r8, [rax + rdx]
        mov rax, rdx
        mov rdx, r8
        dec rcx
    .endw
endproc

_start:
    invoke fib_rec, 20
    print "fib(20) recursive: %d\n", rax
    invoke fib_loop, 90
    print "fib(90) with a loop: %d\n", rax
    sys_exit 0
```

```text
fib(20) recursive: 6765
fib(90) with a loop: 2880067194370816120
```

**3.**

```nasm
; sol3.asm - exercise 3: greatest common divisor, recursive (Euclid)
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

; gcd(a, b) = a if b == 0, else gcd(b, a mod b)
proc gcd, a, b
    .if qword [b] == 0
        return [a]
    .endif
    mov rax, [a]
    xor edx, edx
    div qword [b]
    invoke gcd, qword [b], rdx
endproc

_start:
    invoke gcd, 1071, 462
    print "gcd(1071, 462) = %d\n", rax
    invoke gcd, 17, 5
    print "gcd(17, 5) = %d\n", rax
    sys_exit 0
```

```text
gcd(1071, 462) = 21
gcd(17, 5) = 1
```

**4.** Walk the bits of `exp`: square `base` each step, multiply it into the result where the bit is 1.

```nasm
; sol4.asm - exercise 4: power(base, exp) by repeated squaring
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc power, base, exp
    uses rbx, r12
    mov rax, 1                  ; result
    mov rbx, [base]
    mov r12, [exp]
    .while r12 u> 0
        test r12, 1
        .if !zero
            imul rax, rbx       ; this bit of exp is 1: multiply in
        .endif
        imul rbx, rbx           ; base, base^2, base^4, ...
        shr r12, 1
    .endw
endproc

_start:
    invoke power, 2, 10
    print "2^10 = %d\n", rax
    invoke power, 3, 13
    print "3^13 = %d\n", rax
    invoke power, 7, 0
    print "7^0 = %d\n", rax
    sys_exit 0
```

```text
2^10 = 1024
3^13 = 1594323
7^0 = 1
```

## Going further
- [[PUSH]], [[POP]], [[CALL]], [[RET]], [[ENTER]], [[LEAVE]]
- [[Registers and Calling Conventions]], [[Stack Alignment]]
- [[proc]], [[local]], [[uses]], [[return]], [[invoke]]
- [[crash_report]], [[Debugging with edb and gdb]]

Next: [[Lesson 07 - Files and Errors]]
