---
tags: [layer]
file: include/io.inc
---
# io.inc

Printing and error handling: print numbers in decimal and hex, print C strings, measure and parse strings, and check syscall results in one line ([[or_die]], [[jerr]]). The work is done by small routines in `libnasmkit.a` ([[libnasmkit Routines]]) that use only system calls, so `io.inc` works in `_start` programs without libc as well as in `main` programs.

```nasm
%include "io.inc"
```

## When to use it
- In nearly every program: printing a number with [[sys_write]] alone means converting it to text yourself.
- For error checks after system calls: `or_die "open"` turns a failed call into a clear message and exit status 1.

## What it includes
- [[syscalls.inc]] (so all `sys_*` macros and constants are available).
- [[proc.inc]], so [[proc]], `.if`, `.while` and the other structured macros are always there.
- It is included by most other layers: [[str.inc]], [[file.inc]], [[fmt.inc]], [[dir.inc]], [[term_ansi.inc]], [[spawn.inc]], [[thread.inc]], [[net.inc]], [[hash.inc]].

## Linking
`nkbuild` always links `libnasmkit.a`; only the `io.o` object is pulled in, and only when a macro from this file is used. No libc needed. See [[Building with nkbuild#Linking rules]].

## Registers
Every macro except [[jerr]] calls a System V routine, so it clobbers the caller-saved registers: **rax, rcx, rdx, rsi, rdi, r8–r11**. rbx, rbp and r12–r15 survive. Keep loop counters and pointers in those. [[print_nl]] is a [[print_lit]] (a `write` syscall) and clobbers rax, rcx, rdx, rsi, rdi, r11. See [[Clobbered Registers]].

A common slip: a result in `rax` does not survive the next print.
```nasm
    strlen greeting                 ; rax = 17
    print_lit "length: "            ; rax = 8 (bytes written)!
    print_udec rax                  ; prints 8
```
Move the result to rbx or r12–r15 first, as the program below does.

## Macros

### Output
| Macro | What it does |
|---|---|
| [[print_udec]] | print an unsigned decimal number to stdout |
| [[eprint_udec]] | the same, to stderr |
| [[print_sdec]] | print a signed decimal number to stdout |
| [[eprint_sdec]] | the same, to stderr |
| [[print_hex]] | print `0x` and hex digits, with an optional minimum width |
| [[print_cstr]] | print a NUL-terminated string to stdout |
| [[eprint_cstr]] | the same, to stderr |
| [[print_nl]] | print a newline |

### Strings and numbers
| Macro | What it does |
|---|---|
| [[strlen]] | length of a NUL-terminated string in `rax` |
| [[parse_udec]] | parse an unsigned decimal number; `rdx` = first non-digit |

### Errors
| Macro | What it does |
|---|---|
| [[jerr]] | jump if `rax` holds an error (-4095…-1) |
| [[or_die]] | if `rax` is an error: print "message: reason (errno N)" and exit 1 |
| [[die]] | the same, unconditionally (`rax` must hold -errno) |
| [[eprint_errno]] | print the text for the error in `rax` to stderr and carry on |
| [[errno_str]] | `rax` = the text for an error (`-errno` or `errno`), to put in a message of your own |
| [[fail]] | print a message to stderr and exit 1 |
| [[quit]] | exit with a status after running clean-up (restores a [[term_raw]] terminal) |

The error texts are listed in [[Errno Values]].

### Terminals
| Macro | What it does |
|---|---|
| [[is_tty]] | `rax` = 1 if a file descriptor is a terminal, 0 for a file, a pipe or `/dev/null`: decide on colors, a progress line or a full-screen mode |

## Externs
The routines behind the macros, from `lib/io.asm`: [[nk_strlen]], [[nk_fput_udec]], [[nk_fput_sdec]], [[nk_fput_hex]], [[nk_fput_cstr]], [[nk_parse_udec]], [[nk_errno_str]], [[nk_is_tty]], [[nk_die_errno]], [[nk_exit]], `nk_leave_screen` (used by [[die]] and [[fail]]), and the hook pointer [[nk_exit_hook]]. They follow the System V ABI and may be called directly, from assembly or C.

## Constants
None of its own (uses those of [[syscalls.inc]]).

## Minimal program
```nasm
; l_io.asm - io.inc: numbers, strings and error handling
%include "io.inc"

cstr greeting, "io.inc says hello"
cstr missing,  "/no/such/file"

section .text
global _start
_start:
    print_cstr greeting
    print_nl

    mov rbx, -42
    print_sdec rbx                  ; -42
    print_lit " = "
    print_hex rbx, 16               ; 0xffffffffffffffd6
    print_nl

    strlen greeting                 ; rax = 17
    mov rbx, rax                    ; print_lit would overwrite rax
    print_lit "length: "
    print_udec rbx
    print_nl

    sys_open missing, O_RDONLY
    or_die "cannot open /no/such/file"
    sys_exit 0
```
```text
io.inc says hello
-42 = 0xffffffffffffffd6
length: 17
cannot open /no/such/file: No such file or directory (errno 2)
```
The last line goes to stderr and the exit status is 1.

## Notes
- The `print_*` macros write immediately with one `write` call each; there is no buffer to flush. In a libc program, output from `printf` is buffered and may appear *after* later `print_*` output; call `fflush(NULL)` (`ccall fflush, 0`) before switching.
- [[or_die]], [[die]], [[fail]] and [[quit]] end through `nk_exit`: it runs the clean-up hook (set by [[term_raw]] and [[curses_start]], so the terminal is restored) and then calls `exit_group`. In a libc program, buffered `printf` output that has not been flushed is lost.

## See also
- [[Error Handling]]
- [[Strings - Length vs NUL-terminated]]
- [[file.inc]], [[term_ansi.inc]]
- [[libnasmkit Routines]]
