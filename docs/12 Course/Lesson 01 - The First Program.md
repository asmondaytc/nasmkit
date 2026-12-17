---
tags: [course, lesson]
---
# Lesson 01 - The First Program

**Goal:** write, build and run a program that prints a line and exits, first with nothing but registers and the `syscall` instruction, then with nasmkit's macros. You will know what every line does.

**You need:** nasmkit installed and working ([[Installation and Toolchain]]). No assembly knowledge.

## 1. What a program is, to Linux

A program is a file of machine instructions plus some data. Linux loads it into memory and starts executing at the label you call `_start`. The program cannot draw on the screen or open files by itself: for everything outside its own memory it asks the kernel, with a **system call** ([[Linux System Calls]]).

Talking to the CPU happens through **registers**: 16 small, fast 64-bit storage places named `rax`, `rbx`, `rcx`, `rdx`, `rsi`, `rdi`, `rbp`, `rsp` and `r8` … `r15` ([[Registers and Calling Conventions]]). A system call is made like this:

1. put the system call's **number** in `rax` (1 = write, 60 = exit)
2. put its arguments in `rdi`, `rsi`, `rdx` (then `r10`, `r8`, `r9`)
3. execute [[SYSCALL]]; the kernel does the work and puts the result in `rax`

## 2. Hello, the raw way

```nasm
; hello_raw.asm - the smallest useful program: no macros at all
;   two system calls: write(1, msg, len) and exit(0)

section .rodata
msg:     db "Hello from assembly!", 10     ; 10 = newline
msg_len  equ $ - msg                        ; length, worked out by NASM

section .text
global _start                               ; where the program starts

_start:
    mov rax, 1          ; system call number 1 = write
    mov rdi, 1          ; argument 1: file descriptor 1 = stdout
    mov rsi, msg        ; argument 2: address of the bytes
    mov rdx, msg_len    ; argument 3: how many bytes
    syscall             ; ask Linux to do it

    mov rax, 60         ; system call number 60 = exit
    mov rdi, 0          ; argument 1: exit status 0 = success
    syscall             ; the program ends here
```

Line by line:

- `section .rodata`: what follows is read-only data.
- `msg: db "Hello from assembly!", 10`: the label `msg` names the address of these bytes; `db` (define bytes) puts the characters and a newline (byte 10) there.
- `msg_len equ $ - msg`: `$` is "the current address", so this is the number of bytes since `msg`. NASM computes it; nothing is stored.
- `section .text`: code follows. `global _start` makes the entry point visible to the linker.
- [[MOV]] copies a value into a register. `write(1, msg, msg_len)` is `rax = 1`, `rdi = 1` (stdout), `rsi = msg` (address), `rdx = msg_len`.
- `exit(0)` is `rax = 60`, `rdi = 0`. Exit never returns.

Build and run it (from the `course/01-first-program` folder, or press F7 then F5 in Lite XL):

```sh
nkbuild hello_raw.asm
./build/hello_raw
```

```text
Hello from assembly!
```

[[Building with nkbuild|nkbuild]] ran two programs for you: `nasm` (assembly text to machine code in an object file) and `ld` (object file to executable). It prints both command lines, so nothing is hidden.

`nk run hello_raw.asm` does both steps in one command: it builds, then runs. This course mostly writes the two steps out, so you see each one; use whichever you like.

## 3. The exit status

The number given to exit is what the shell sees in `$?`. Programs use 0 for success and anything else for failure.

```nasm
; exit_status.asm - a program that prints nothing and exits with status 42
;   try:  ./build/exit_status; echo $?

section .text
global _start

_start:
    mov rax, 60         ; exit
    mov rdi, 42         ; the status the shell will see in $?
    syscall
```

```text
$ ./build/exit_status; echo $?
42
```

## 4. The same with macros

nasmkit's [[print_lit]] and [[sys_exit]] write those `mov`s and the `syscall` for you:

```nasm
; hello_macros.asm - the same as hello_raw.asm, with nasmkit macros
%include "syscalls.inc"

section .text
global _start

_start:
    print_lit "Hello from assembly!", 10
    sys_exit 0
```

```text
Hello from assembly!
```

The program does the same two system calls as `hello_raw`. The instructions differ slightly: nasmkit macros load the registers with `push`/`pop` instead of `mov`, which lets you pass any register as any argument ([[How Macro Arguments Are Passed]]). [[print_lit]] defines the bytes in `.rodata`, works out their length and calls `write`. [[sys_exit]] loads `rax` and `rdi` and makes the system call. Press F1 in Lite XL on any macro to read its note, and Ctrl+Alt+E on a macro line to see exactly the instructions it becomes. The rest of the course uses macros once you have seen the raw version.

## 5. Your tools

Besides `nasm` and `ld`, the kit gives you a few tools you will use every day. You do not need them yet; it helps to know they are there:

- **[[nk]]** is one command for all of them: `nk run` (build and run), `nk watch` (build and run again every time you save), `nk test` (run your tests), `nk debug` (step through the program in gdb), and `nk doc print`, which shows the note for any macro or tool in the terminal.
- **[[nklint]]** runs at every build and warns about the most common mistakes in assembly: a value destroyed by a macro, a field written with the wrong size. Lesson 3 shows the first.
- **Lite XL**, set up by the kit ([[Lite XL Workflow]]): F7 builds, F5 runs, F1 opens the note for the word under the caret, F6 runs your tests, and Ctrl+Shift+F9 steps through the program right in the editor, with the registers in a panel.

[[Lesson 15 - The Everyday Loop]] puts them together into one way of working; you can take it any time after lesson 9.

## Exercises

1. Print your name on one line and a short description on a second line, with a single [[print_lit]].
2. Without macros, write a message to **stderr** (file descriptor 2) and exit with status 1.
3. Print `bye` and exit with status 7; check `$?` in the shell.
4. Without macros: given the string `"one two three"`, print only `two` and a newline. Hint: `write` takes any address and any length.

## Solutions

**1.** A literal can be several pieces separated by commas, including the byte 10 for a newline:

```nasm
; sol1.asm - exercise 1: two lines with one write
%include "syscalls.inc"

section .text
global _start

_start:
    print_lit "Ada Lovelace", 10, "programmer since 1843", 10
    sys_exit 0
```

```text
Ada Lovelace
programmer since 1843
```

**2.** Only `rdi` changes: 2 instead of 1.

```nasm
; sol2.asm - exercise 2: a message on stderr (file descriptor 2), raw
section .rodata
err:     db "something went wrong", 10
err_len  equ $ - err

section .text
global _start

_start:
    mov rax, 1          ; write
    mov rdi, 2          ; fd 2 = stderr
    mov rsi, err
    mov rdx, err_len
    syscall
    mov rax, 60
    mov rdi, 1          ; a failure status
    syscall
```

```text
something went wrong
```

(`echo $?` prints 1.)

**3.**

```nasm
; sol3.asm - exercise 3: print "bye" and exit with status 7
%include "syscalls.inc"

section .text
global _start

_start:
    print_lit "bye", 10
    sys_exit 7
```

```text
bye
```

**4.** `msg + 4` is an address NASM can compute: four bytes after `msg`. `xor edi, edi` is the usual way to set a register to 0 (it is shorter than `mov rdi, 0`; writing a 32-bit register clears the upper half too, see [[Operand Sizes and Zero Extension]]).

```nasm
; sol4.asm - exercise 4: print only the middle word of a longer string
;   write takes an address and a count, so any slice of memory can be written
section .rodata
text: db "one two three", 10

section .text
global _start

_start:
    mov rax, 1
    mov rdi, 1
    mov rsi, text + 4   ; start at "two"
    mov rdx, 3          ; three bytes
    syscall
    mov rax, 1
    mov rdi, 1
    mov rsi, text + 13  ; the newline at the end
    mov rdx, 1
    syscall
    mov rax, 60
    xor edi, edi        ; status 0 (xor of a register with itself = 0)
    syscall
```

```text
two
```

## Going further
- [[sys_write]], [[sys_exit]], [[print_lit]]: the reference notes
- [[Linux System Calls]]: how the kernel interface works
- [[Your First Program]]: the same ground, faster
- [[Debug Info and .nolist Macros]]: why gdb shows your line, not the macro's

Next: [[Lesson 02 - Data and Memory]]
