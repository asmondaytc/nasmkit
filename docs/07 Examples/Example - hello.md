---
tags: [example, layer/syscalls, layer/io]
source: examples/hello.asm
---
# Example - hello

The smallest useful nasmkit program. It prints a greeting, its own process ID and the number of command-line arguments, then exits. No libc: it uses system calls and two routines from `libnasmkit.a`, and `nkbuild` links it with `ld`.

**Shows:** [[print_lit]], [[sys_getpid]], [[print_udec]], reading `argc` from the stack at `_start`, [[sys_exit]].

## Build and run

```sh
make run-hello                         # build examples/hello.asm and run it
tools/nkbuild examples/hello.asm       # or build it yourself...
examples/build/hello one two three     # ...and run it with arguments
```

In Lite XL, open `examples/hello.asm` and press **F5**: it builds, then runs the program in a terminal (without arguments). See [[Lite XL Workflow]] and [[Building with nkbuild]].

```text
$ examples/build/hello
Hello from NASM on Linux x86-64!
My PID is 816982
I was given 0 argument(s).
$ examples/build/hello one two three
Hello from NASM on Linux x86-64!
My PID is 816983
I was given 3 argument(s).
```

The PID is different every run.

## The source

```nasm
; hello.asm - pure system calls, no libc. Linked with ld.
;   build: tools/nkbuild examples/hello.asm

%include "syscalls.inc"
%include "io.inc"

section .text
global _start

_start:
    print_lit "Hello from NASM on Linux x86-64!", 10

    print_lit "My PID is "
    sys_getpid
    print_udec rax
    print_lit 10

    ; argc is at [rsp] on entry to _start
    print_lit "I was given "
    mov rax, [rsp]
    dec rax
    print_udec rax
    print_lit " argument(s).", 10

    sys_exit 0
```

## Walkthrough

### Includes
`%include "syscalls.inc"` brings in every `sys_*` macro, the constants (`STDOUT`, `O_RDONLY`, ...) and [[print_lit]]. It also sets `default rel`. `%include "io.inc"` adds [[print_udec]] and the other printing and error macros; `io.inc` includes `syscalls.inc` itself, so the first line is optional. See [[syscalls.inc]] and [[io.inc]].

### Entry point
`global _start` and the `_start:` label make this a program without libc. `nkbuild` sees no `global main` and links with `ld`. The difference between the two kinds of program is in [[Program Entry - _start vs main]].

### Printing a fixed string
```nasm
    print_lit "Hello from NASM on Linux x86-64!", 10
```
[[print_lit]] takes any `db`-style list. It puts the bytes in `.rodata`, works out the length at assembly time, and calls [[sys_write]] on `STDOUT`. The `10` is the newline byte. `print_lit 10` on its own prints a newline (the same as [[print_nl]]).

### A system call with a result
```nasm
    sys_getpid
    print_udec rax
```
[[sys_getpid]] leaves the process ID in `rax`. [[print_udec]] prints any 64-bit value as unsigned decimal. Its argument can be a register, an immediate, a label or `qword [mem]`; see [[How Macro Arguments Are Passed]].

### argc from the stack
```nasm
    mov rax, [rsp]
    dec rax
```
When the kernel starts a `_start` program, `rsp` points at `argc`, followed by the `argv` pointers. The count includes the program name, so `dec rax` gives the number of real arguments. This has to happen before anything moves `rsp`; `print_lit` does not (its pushes and pops balance). [[Recipe - Process Command-Line Arguments]] covers the whole stack layout.

### Exit
[[sys_exit]] ends the process with status 0. A `_start` program has nothing to return to: falling off the end crashes with a segmentation fault.

## Things to try

1. Print the parent's process ID too. There is no `sys_getppid` macro, but the generic [[sys]] macro takes a syscall number: `sys 110` (`SYS_getppid` on x86-64) leaves it in `rax`.
2. Print the PID in hex with [[print_hex]]: `print_hex rax`.
3. Print `argv[0]`, the program's own name: it is a NUL-terminated string at `[rsp + 8]`, so `mov rbx, [rsp + 8]` then `print_cstr rbx` ([[print_cstr]]).
4. Exit with the argument count as the status (`sys_exit rax`), then check it with `echo $?` in the shell.
5. Step through it in a debugger (F9 or Shift+F9 in Lite XL, see [[Debugging with edb and gdb]]). Each macro line is one step, because every macro is `.nolist` ([[Debug Info and .nolist Macros]]).

## See also
- [[Your First Program]]: the same ideas, built up step by step
- [[Example - cat]]: walks through `argv`
- [[Linux System Calls]]
- [[Clobbered Registers]]: why the value is used straight after `sys_getpid`
