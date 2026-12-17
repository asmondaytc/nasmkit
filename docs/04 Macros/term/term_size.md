---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_size

Get the size of the terminal: `rax` = rows, `rdx` = columns.

## Syntax
```nasm
term_size
```

## Parameters
None. It asks about the terminal on stdout.

## Result
- `rax` = number of rows, `rdx` = number of columns.
- If stdout is not a terminal (redirected to a file or pipe): 24 rows, 80 columns.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; tsize.asm - the terminal's size
%include "term_ansi.inc"
%include "fmt.inc"

section .text
global _start
_start:
    term_size
    mov rbx, rax
    print "%d rows, %d columns\n", rbx, rdx
    sys_exit 0
```
```text
$ stty rows 30 cols 100; ./build/tsize
30 rows, 100 columns
$ ./build/tsize | cat
24 rows, 80 columns
```

## Notes
- **Without a terminal** (output into a file or a pipe, or from cron) the answer is 24 rows by 80 columns, a guess, not an error. To tell the two apart, ask [[is_tty]] `STDOUT` first.
- The size changes when the user resizes the window. A full-screen program that calls `term_size` before every redraw (as `apps/todo` does) follows the new size at its next key press. (The kernel also sends `SIGWINCH` on a resize; nasmkit does not handle it.)
- Save `rdx` before printing anything: [[print]] clobbers it. The example keeps `rax` in `rbx` and passes `rdx` straight to `print`, which reads its arguments before changing anything.

## Under the hood
`ioctl(1, TIOCGWINSZ, &ws)` (request 0x5413); rows and columns are the first two 16-bit fields of `struct winsize`.

## See also
- [[term_goto]], [[term_ansi.inc]], [[Application - todo]]
