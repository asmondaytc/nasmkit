---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_addspan

The general form of [[curses_addn]]: LEN bytes of text (or up to the NUL), its first SKIP columns left out, at most COLS columns drawn at the cursor. For a text viewer that scrolls sideways, and for a line drawn in pieces of different colors (search matches, syntax colors): each piece passes on the columns left and the SKIP left.

## Syntax
```nasm
curses_addspan PTR, LEN, SKIP, COLS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | the text (UTF-8) | register, label, string literal, `qword [mem]` |
| `LEN` | its length in bytes; -1 = up to the NUL | register, immediate, `qword [mem]` |
| `SKIP` | columns of the text to leave out at the left (0 = none) | register, immediate, `qword [mem]` |
| `COLS` | the most columns to draw (0 or less: nothing) | register, immediate, `qword [mem]` |

## Result
- `rax` = the columns drawn (at most `COLS`).
- `rdx` = what is left of `SKIP`: more than 0 when the whole text lay left of the visible part. Pass it as `SKIP` of the next piece, and `COLS − rax` as its `COLS`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_addspan.asm - curses_addspan: scrolling sideways, and a line in two
; colors drawn in pieces
%include "ncurses.inc"

cstr line, "日本語 and English, side by side"

section .text
global main
cfunc main
    curses_start
    curses_color 1, COLOR_BLACK, COLOR_YELLOW
    ; the same line scrolled 0, 1, 2 and 7 columns to the left, 12 shown
    mvprint 0, 0, "skip 0 |"
    curses_addspan line, -1, 0, 12
    curses_print "|"
    mvprint 1, 0, "skip 1 |"
    curses_addspan line, -1, 1, 12      ; 日 is cut in half: a space
    curses_print "|"
    mvprint 2, 0, "skip 2 |"
    curses_addspan line, -1, 2, 12
    curses_print "|"
    mvprint 3, 0, "skip 7 |"
    curses_addspan line, -1, 7, 12
    curses_print "|"
    ; pieces: "日本語 " plain, "and" in color, the rest plain; the whole
    ; line scrolled 3 columns and cut to 14
    mvprint 5, 0, "pieces |"
    mov r12, 3                          ; columns still to leave out
    mov r13, 14                         ; columns left
    lea rbx, [line]
    curses_addspan rbx, 10, r12, r13    ; 3 characters of 3 bytes, a space
    sub r13, rax
    mov r12, rdx
    ccall attron, COLOR_PAIR(1)
    lea rbx, [line + 10]
    curses_addspan rbx, 3, r12, r13     ; "and"
    sub r13, rax
    mov r12, rdx
    ccall attroff, COLOR_PAIR(1)
    lea rbx, [line + 13]
    curses_addspan rbx, -1, r12, r13    ; the rest, up to the NUL
    curses_print "|"
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux; `and` in the last row is black on yellow):
```text
skip 0 |日本語 and E|
skip 1 | 本語 and En|
skip 2 |本語 and Eng|
skip 7 |and English,|

pieces | 語 and Englis|
```

## Notes
- UTF-8 aware: each character takes the columns [[char_width]] gives it (CJK characters and most emoji 2, combining accents 0, drawn with the character before them); control characters (a tab too) and broken UTF-8 show as `?`.
- **A wide character cut by an edge** shows as spaces for its visible half: cut by the left edge (`skip 1` above) or by the right edge, so the columns always add up.
- A combining accent at the start of the text (or of a piece) is drawn only with a character of the same call: let a piece start at a character, not at an accent (view gives an accent the color of the character before it).
- A sequence cut by `LEN` shows as `?` per byte: let pieces end between characters.
- With `LEN` = -1 a NUL ends the text; with a length, a NUL byte inside shows as `?`.

## Under the hood
```nasm
    ; rdi = PTR, rsi = LEN, rdx = SKIP, rcx = COLS
    call nk_curses_addspan              ; lib/curses.asm
```
Per character: [[utf8_decode]], [[char_width]], then skipped, drawn with `addnstr`, or (at an edge) spaces; the loop stops at the first character that does not fit.

## See also
- [[curses_addn]], [[curses_addn_tail]], [[Application - view]], [[ncurses.inc]]
