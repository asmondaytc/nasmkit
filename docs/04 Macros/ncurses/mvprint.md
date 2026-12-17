---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# mvprint

Write formatted text at a row and column of the curses screen, with nasmkit's own formats (the same as [[print]]: `%d %u %x %s %c %f`, widths, `-` for left alignment). Use it instead of C's `printw`/`mvprintw`.

## Syntax
```nasm
mvprint ROW, COL, FORMAT, args...
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ROW`, `COL` | position, 0-based: row 0 is the top line | register, immediate, `qword [mem]` |
| `FORMAT` | a format string, as for [[print]] | string literal, label, register |
| `args` | up to 8 values for the format | register, immediate, label, `qword [mem]`, string literal |

## Result
- `rax` = 0 if the text was placed, -1 (`ERR`) if the position is outside the window (nothing is drawn then) or the text ran past the bottom right corner (the rest is cut).
- A negative `ROW` does not fail: the text goes at the cursor, as with [[curses_print]].
- Like all curses drawing, nothing appears until `ccall refresh`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_print.asm - mvprint: formatted text at a row and column
%include "ncurses.inc"

section .data
score: dq 1250

section .text
global main
cfunc main
    curses_start
    mov rbx, 3
    mvprint 0, 0, "score %6d", qword [score]
    mvprint 1, 0, "lives %d of %d", rbx, 5
    mvprint 2, 0, "%-8s|%8s|", "left", "right"
    mvprint 3, 0, "hex %x, char %c, UTF-8: déjà vu", 255, 'A'
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text
score   1250
lives 3 of 5
left    |   right|
hex ff, char A, UTF-8: déjà vu
```

## Notes
- **Why not `printw`?** It is a C variadic function with C's format language (`%ld` for 64-bit numbers, `%d` reads only 32 bits). `mvprint` takes 64-bit arguments like every nasmkit macro, in any registers, and checks them when assembling.
- The text is formatted into a 1024-byte buffer (longer results are cut), the cursor is moved with `move`, and the text is drawn with `addstr` in the current attributes (`attron`).
- Text that runs past the right edge wraps to the next line, as with `addstr`; text that would go past the bottom right corner is cut.
- Arguments may be in any register: they are all saved before anything is overwritten.

## Under the hood
```nasm
    ; push the arguments, then
    call nk_curses_vprint               ; (row, col, format, args, count)
```

## See also
- [[curses_print]] (at the cursor), [[curses_addn]] (cut to columns)
- [[print]], [[sprint]], [[print#Conversions|print (conversions)]], [[curses_color]], [[ncurses.inc]]
