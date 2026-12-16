---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_goto

Move the cursor to a row and column. Both count from 1, as the terminal does: the top-left corner is `term_goto 1, 1`.

**Emits:** `ESC [ROW;COLH`, with the numbers in decimal, for example `ESC [5;10H`.

## Syntax
```nasm
term_goto ROW, COL
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ROW` | line number, 1 = top | register, immediate, `equ` constant, `qword [mem]` |
| `COL` | column number, 1 = left | register, immediate, `equ` constant, `qword [mem]` |

Values are computed at run time, so registers work. Any register combination is safe, including `term_goto rsi, rdi`. No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The sequence goes to stdout with one `write` system call.
- `rax` = the `write` result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    term_clear
    term_goto 5, 10             ; row 5, column 10
    print_lit "at 5,10"
    mov rbx, 7
    term_goto rbx, 1            ; any operand: registers too
    print_lit "at row 7", 10
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[2J^[[H^[[5;10Hat 5,10^[[7;1Hat row 7
```

## Notes
- **Row first, then column**, like the escape sequence. This is the opposite of x, y order.
- Rows and columns start at 1. A 0 is treated as 1 by terminals. Values past the edge are clamped to the last row or column.
- Numbers are printed unsigned: a negative register value becomes a huge number, which the terminal clamps.
- The terminal size is not checked. To find it, use [[sys_ioctl]] with `TIOCGWINSZ` on stdout.
- For row 1, column 1 the literal [[term_home]] is shorter.
- Unlike the literal macros, this calls a `libnasmkit` routine, so it has the full `nk_*` clobber list (`r8`–`r10` included). See [[Clobbered Registers]].

## Under the hood
```nasm
    push ROW
    push COL
    pop rsi
    pop rdi
    call nk_term_goto     ; builds "ESC[" row ";" col "H" in a buffer, one write
```
See [[nk_term_goto]].

## See also
- [[term_home]], [[term_clear]]
- [[term_sgr]]: the other run-time sequence macro
- [[Example - ansi_demo]]
- [[term_ansi.inc]]
