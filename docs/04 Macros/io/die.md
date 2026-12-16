---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# die

Print `message: <error text> (errno N)` to stderr and exit with status 1. `rax` must hold `-errno`, as a failed system call leaves it. `die` never returns.

## Syntax
```nasm
die "message"
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `"message"` | text printed before the colon | a string literal, or a `db`-style list: `"open ", "config"` |
| (`rax`) | the error, as `-errno` | set by the failed call |

## Result
- stderr gets `message: <text> (errno N)` and a newline, for example `open /etc/shadow: Permission denied (errno 13)`.
- If [[term_raw]] is active, the terminal is restored first (mode, colors, cursor, alternate screen): see [[term_cleanup]].
- The process exits with status 1, through [[quit]]'s routine `nk_exit` and then `exit_group` (all threads end).
- Never returns.

## Registers
Does not return, so nothing is preserved. The output is built with `write` system calls only.

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    sys_open path, O_RDONLY
    test rax, rax
    js .error
    print_lit "opened", 10
    sys_exit 0
.error:
    die "open /etc/shadow"      ; rax = -errno here

section .rodata
path: db "/etc/shadow", 0
```
```text
open /etc/shadow: Permission denied (errno 13)
```
Run as an ordinary user. The exit status is 1.

## Notes
- In a full-screen program ([[term_raw]] or [[curses_start]]) the terminal is given back *before* the message is printed, so the message stays visible on the normal screen.
- `die` does not check `rax`. Use it at a place you only reach on error, or use [[or_die]], which checks for you.
- If `rax` is not `-errno` the message is wrong: with `rax` = 0 it prints `Unknown error (errno 0)`.
- **Known texts.** 62 errno values have a text, the same wording as glibc's `strerror`: every one in [[Errno Values]], which covers what file, process, memory, terminal and network calls normally return. Any other prints `Unknown error`, and the number still tells you which: `Unknown error (errno 61)` is ENODATA. Look numbers up with `errno 61` (from `moreutils`).
- **libc programs:** `die` calls `exit_group` directly. Text you printed with `printf` or other C stdio functions and that is still in the C buffer is lost, for example when stdout is a pipe or a file. Call `ccall fflush, 0` first if that matters. Output from nasmkit macros is never buffered and is never lost.
- The message is a literal. To include a file name or number, print the parts with [[eprint_lit]], [[eprint_cstr]] and [[eprint_errno]], then end with [[quit]] `1`.
- **Terminal programs:** once [[term_raw]] has run, `die` prints its message and then restores the terminal before exiting: the mode, colors, cursor and alternate screen go back to how the program found them. Because the message comes first, a message printed on the alternate screen vanishes when the terminal switches back. If the program uses [[term_alt_screen]], call [[term_cleanup]] before `die` so the message lands on the normal screen.

## Under the hood
```nasm
    ; die "open /etc/shadow"  expands to:
    neg rax                         ; errno, positive
    push rax                        ; keep it across the write
    eprint_lit "open /etc/shadow", ": "
    pop rdi
    call nk_die_errno               ; text, " (errno N)\n", then nk_exit(1):
                                    ; run nk_exit_hook (terminal clean-up), exit_group(1)
```
See [[nk_die_errno]] and [[nk_errno_str]].

## See also
- [[or_die]]: die only if `rax` is an error
- [[fail]]: exit with a message when there is no errno
- [[quit]]: exit with clean-up, no message
- [[eprint_errno]]: print the text and carry on
- [[jerr]]
- [[Error Handling]]
