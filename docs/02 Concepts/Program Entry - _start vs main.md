---
tags: [concept, entry]
---
# Program Entry - _start vs main

A nasmkit program begins in one of two places:

- **`_start`**: the kernel jumps straight to your code. No C library, no start-up code, nothing between you and the machine. Linked with `ld`.
- **`main`**: the C library's start-up code runs first, sets up libc, then calls your `main` like a C function. Needed for any C library (libc, ncurses, GTK, SDL2). Linked with `gcc -no-pie`.

[[Building with nkbuild|nkbuild]] picks the linker from which one you declare with `global` (see [[Building with nkbuild#Linking rules]]).

| | `_start` | `main` |
|---|---|---|
| declare | `global _start` | `global main` |
| linked by | `ld` | `gcc -no-pie` |
| `argc` | `[rsp]` | `edi` |
| `argv` | `rsp + 8` (the array itself is on the stack) | `rsi` (a pointer to the array) |
| `envp` | after `argv`'s terminating 0 | `rdx` |
| stack on entry | `rsp % 16 == 0` | `rsp % 16 == 8` (a return address was pushed) |
| registers you must preserve | none | `rbx`, `rbp`, `r12`–`r15` ([[cfunc]] does it) |
| end the program | [[sys_exit]] (returning crashes) | `ret` with the status in `eax`, or [[sys_exit]] |
| can use | system calls, `libnasmkit.a` | everything, plus C functions with [[ccall]] |
| binary size of a hello world | a few KB, static | larger, dynamically linked to libc |

## The stack at _start

The kernel starts the program with this on the stack, from `rsp` upwards:

```text
rsp + 0                   argc                     number of arguments, including the program name
rsp + 8                   argv[0]                  pointer to the program name
rsp + 16                  argv[1]                  pointer to the first argument
...
rsp + 8*argc              argv[argc-1]
rsp + 8*argc + 8          0                        end of argv
rsp + 8*argc + 16         envp[0]                  pointer to "NAME=value"
...
                          0                        end of envp
                          auxiliary vector, then the strings themselves
```

All strings are NUL-terminated. A program that prints all of it:

```nasm
; args.asm - argc, argv and envp from the stack at _start
%include "io.inc"

section .text
global _start
_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv: array of r12 pointers, then a 0
    lea r14, [r13 + r12*8 + 8]  ; envp: starts after argv's 0

    print_lit "argc = "
    print_udec r12
    print_nl

    xor ebx, ebx                ; i = 0
.arg:
    cmp rbx, r12
    jae .env
    print_lit "argv["
    print_udec rbx
    print_lit "] = "
    print_cstr qword [r13 + rbx*8]
    print_nl
    inc rbx
    jmp .arg

.env:
    xor ebx, ebx                ; count environment strings
.count:
    cmp qword [r14 + rbx*8], 0
    je .done
    inc rbx
    jmp .count
.done:
    print_udec rbx
    print_lit " environment variables, the first is "
    print_cstr qword [r14]
    print_nl
    sys_exit 0
```

Run with a small environment (`env -i` starts it with only the variables given):

```text
$ env -i HOME=/home/you PATH=/usr/bin ./build/args one "two words"
argc = 3
argv[0] = ./build/args
argv[1] = one
argv[2] = two words
2 environment variables, the first is HOME=/home/you
```

Note `r13` = `rsp + 8` is computed **once**, at the start, into a register. Every macro pushes onto the stack, so `rsp` moves; reading `[rsp + 8]` later gives something else (see [[How Macro Arguments Are Passed#Why rsp-relative arguments break]]). The `plain` template does the same with `r12`/`r13` ([[Starting a Program with nknew]]).

## main

`main` is called as `int main(int argc, char **argv, char **envp)`:

```nasm
; margs.asm - argc and argv in main, return value as exit status
%include "ccall.inc"
%include "io.inc"

section .text
global main
cfunc main                      ; int main(int argc, char **argv)
    mov r12d, edi               ; argc (32-bit int: edi)
    mov r13, rsi                ; argv (pointer: rsi)
    print_lit "argc = "
    print_udec r12
    print_lit ", last argument = "
    print_cstr qword [r13 + r12*8 - 8]
    print_nl
    mov eax, r12d               ; return argc: becomes the exit status
cret
```

```text
$ ./build/margs a b
argc = 3, last argument = b
$ echo $?
3
```

Things to know:

- `main` is a function called by C, so it must preserve `rbx`, `rbp` and `r12`–`r15`, and return with `ret`. [[cfunc]] / [[cret]] do both, and make those six registers free for your own use inside.
- [[proc]] works for `main` too, with named arguments: `proc main, argc, argv` stores `rdi`/`rsi` at `[argc]` and `[argv]`. `argc` is a C `int`, so only its low 32 bits are defined: read it as `dword [argc]` (`movsxd rax, dword [argc]`), [[uses]] saves only what you change, and [[return]] `0` ends it. `tests/proc_c_test.asm` is a complete `proc main` program.
- `argc` is a C `int`: read `edi`, not `rdi` (the upper half is not guaranteed). `mov r12d, edi` also clears the upper half of `r12`.
- The return value in `eax` becomes the exit status. Only the low 8 bits reach the shell: `return 256` exits with 0.
- Returning from `main` runs C's `exit`: `atexit` handlers run and `stdio` buffers are flushed. [[sys_exit]] skips all of that: unflushed `printf` output is lost.

## Ending a _start program

There is no caller to return to from `_start`. A `ret` pops `argc` as a return address and jumps there; running off the end executes whatever bytes follow. Both crash:

```nasm
%include "io.inc"
section .text
global _start
_start:
    print_lit "no exit", 10
```

```text
no exit
Segmentation fault         ./build/noexit
```

Always end with `sys_exit STATUS`, or with [[fail]] / [[or_die]], which exit for you.

## Getting the entry point wrong

| Mistake | What happens |
|---|---|
| no `global _start` (label typo, or the line forgotten) | `ld` warns `cannot find entry symbol _start; defaulting to 0000000000401000` and builds anyway. The program starts at the first instruction of `.text`, which may happen to work or may crash. |
| `cfunc main` without `global main` | `nkbuild` sees no `global main` and uses `ld`; the same warning, then a crash when `main` returns |
| `global _start` with `%include "gtk.inc"` (or ncurses/sdl2) | the layer forces `gcc`, whose C start-up code also defines `_start`: `multiple definition of '_start'` and `undefined reference to 'main'` |
| `extern printf` in a `_start` program | linked with `ld`, no libc: `undefined reference to 'printf'` |

The exact messages are in [[Troubleshooting]].

## Mixing printf and print macros

In a `main` program you can use both nasmkit's print macros and C's `printf`. They do not share a buffer: the print macros write immediately with a system call, while `printf` collects output in a buffer and writes it later (at a newline when the output is a terminal, when the buffer fills when it is a pipe or file, and at exit).

```nasm
; mix.asm - printf is buffered, print_lit is not
%include "ccall.inc"
%include "io.inc"
extern printf, fflush, stdout

section .rodata
cstr first, "1. from printf", 10

section .text
global main
cfunc main
    ccall printf, first
    print_lit "2. from print_lit", 10
    xor eax, eax
cret
```

```text
$ ./build/mix
1. from printf
2. from print_lit
$ ./build/mix | cat
2. from print_lit
1. from printf
```

Through a pipe the order is reversed. Call `ccall fflush, 0` (0 = flush every stream) after `printf` output that must come first, or use one kind of output only. With the `fflush` line added before `print_lit`, the piped output is in order:

```text
$ ./build/mix | cat
1. from printf
2. from print_lit
```

## Which to choose

- **`_start`** for command-line tools, servers, anything that needs only the kernel: small, fast to start, and every instruction is yours. The `plain`, `structured`, `terminal`, `cli`, `server`, `worker` and `project` templates (the ones with arguments record them with [[args_init]], so [[arg]] and [[opts_parse]] work).
- **`main`** as soon as you need one C function. The `libc`, `ncurses`, `gtk` and `sdl2` templates.

## See also
- [[Building with nkbuild]]
- [[Starting a Program with nknew]]
- [[Stack Alignment]]
- [[Registers and Calling Conventions]]
- [[Recipe - Process Command-Line Arguments]]
- [[sys_exit]], [[cfunc]], [[cret]]
