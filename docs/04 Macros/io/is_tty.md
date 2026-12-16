---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# is_tty

Ask whether a file descriptor is a terminal: `rax` = 1 for a terminal, 0 for a file, a pipe, `/dev/null`, a socket or a descriptor that is not open. Like C's `isatty`.

## Syntax
```nasm
is_tty FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | the file descriptor (`STDIN`, `STDOUT`, `STDERR` or one you opened) | register, immediate, `qword [mem]` |

## Result
- `rax` = 1 if `FD` is a terminal, else 0. There is no error value: a closed `FD` is simply not a terminal.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; is_tty.asm - which of stdin, stdout, stderr is a terminal?
%include "fmt.inc"

section .text
global _start
_start:
    xor ebx, ebx                    ; fd 0, 1, 2
.next:
    is_tty rbx
    .if rax
        eprint "fd %d: a terminal\n", rbx
    .else
        eprint "fd %d: not a terminal (a file, a pipe, /dev/null)\n", rbx
    .endif
    inc rbx
    cmp rbx, 3
    jb .next
    sys_exit 0
```
Run in a terminal, once with stdin from `/dev/null`, once with the output going into a pipe:
```text
$ ./build/is_tty < /dev/null
fd 0: not a terminal (a file, a pipe, /dev/null)
fd 1: a terminal
fd 2: a terminal
$ ./build/is_tty 2>&1 | cat
fd 0: a terminal
fd 1: not a terminal (a file, a pipe, /dev/null)
fd 2: not a terminal (a file, a pipe, /dev/null)
```

## Notes
- **Typical uses:** colors and progress lines only when `is_tty STDOUT` (or `STDERR`) is 1, as `ls` and `grep --color=auto` do; a full-screen program ([[term_raw]], [[ncurses.inc]]) that refuses to start without a terminal; asking for a confirmation only when `is_tty STDIN` is 1, and otherwise requiring a `--yes` option.
- [[term_size]] answers 24 rows by 80 columns when stdout is not a terminal, a guess and not an error: `is_tty STDOUT` tells the two cases apart.
- It asks the terminal driver for its settings (the `TCGETS` [[sys_ioctl]]), the same test as `isatty`. Nothing is changed.

## Under the hood
```nasm
    ; is_tty rbx  expands to:
    __nk_load_c rbx              ; rdi = FD
    call nk_is_tty
```
[[nk_is_tty]] makes the `ioctl(FD, TCGETS, buffer)` call with a buffer on its stack: 0 (success) gives 1, any error (`-ENOTTY`, `-EBADF`) gives 0.

## See also
- [[term_size]], [[term_raw]], [[term_ansi.inc]]
- [[io.inc]]
