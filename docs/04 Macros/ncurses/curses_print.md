---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_print

Write formatted text at the cursor, with nasmkit's formats: [[mvprint]] without the row and column. For text that goes on after other text, or after a change of attributes in the middle of a line.

## Syntax
```nasm
curses_print FORMAT, args...
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FORMAT` | a format string, as for [[print]] (`%d %u %x %s %c %f`, widths, `-`) | string literal, label, register |
| `args` | up to 8 values for the format | register, immediate, label, `qword [mem]`, string literal |

## Result
- `rax` = 0, or -1 (`ERR`) if the text ran past the bottom right corner of the window (the rest is cut).
- The cursor stands after the text.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_print.asm - curses_print: formatted text at the cursor
%include "ncurses.inc"

section .text
global main
cfunc main
    curses_start
    mov rbx, 42
    ccall move, 1, 4
    curses_print "answer: "
    ccall attron, A_BOLD
    curses_print "%d", rbx              ; goes on where the text stopped
    ccall attroff, A_BOLD
    curses_print " (hex %x, %s)", rbx, "found"
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux; `42` is bold):
```text

    answer: 42 (hex 2a, found)
```

## Notes
- The text is formatted into a 1024-byte buffer (longer results are cut) and drawn with `addstr`: it is not cut to columns, and wraps at the right edge. To keep formatted text inside a field, [[sprint]] it into a buffer and draw that with [[curses_addn]].
- Arguments may be in any register: they are all saved before anything is overwritten.

## Under the hood
```nasm
    ; push the arguments, then
    call nk_curses_vprint               ; (row -1 = at the cursor, 0, format, args, count)
```

## See also
- [[mvprint]], [[print]], [[sprint]], [[curses_addn]], [[ncurses.inc]]
