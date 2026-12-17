---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_addn

Draw a NUL-terminated UTF-8 string at the cursor, cut to at most COLS columns. UTF-8 aware: each character takes the columns [[char_width]] gives it (CJK characters and most emoji 2, combining accents 0, drawn with the character before them); control characters (a tab too) and broken UTF-8 show as `?`. A wide character that does not fit is not half-drawn: its column is left as a space. For lists, file names, table cells: anything that must stay inside a field.

## Syntax
```nasm
curses_addn TEXT, COLS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TEXT` | a NUL-terminated UTF-8 string | register, label, string literal, `qword [mem]` |
| `COLS` | the most columns to use (0 or less: nothing is drawn) | register, immediate, `qword [mem]` |

## Result
- `rax` = the columns used, at most `COLS`: the text's width when it fits, else `COLS` (a wide character that did not fit counts as the space left for it).
- The cursor stands after the text. Nothing appears until `ccall refresh`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_addn.asm - curses_addn: names cut to an 11-column field
%include "ncurses.inc"

cstr n1, "short"
cstr n2, "a much longer name"
cstr n3, "日本語のファイル"            ; 8 wide characters: 16 columns
cstr n4, "café crème"

section .data
names: dq n1, n2, n3, n4, 0

section .text
global main
cfunc main
    curses_start
    xor ebx, ebx
    .while qword [names + rbx*8] != 0
        ccall move, rbx, 0
        curses_print "|"
        curses_addn qword [names + rbx*8], 11
        mov r12, rax                    ; columns used
        mov r13, 11
        sub r13, r12
        curses_pad r13                  ; up to the next "|"
        curses_print "| %d columns", r12
        inc rbx
    .endw
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text
|short      | 5 columns
|a much long| 11 columns
|日本語のフ | 11 columns
|café crème | 10 columns
```
`日本語のファイル` is 16 columns; after 5 wide characters one column is left, too narrow for `ァ`, so it stays a space. `café crème` here is written with a combining accent: 12 bytes, 10 columns.

## Notes
- Draws on `stdscr` in the current attributes ([[curses_color]], `attron`); combine it with [[curses_fill]] for a bar to the right edge and with [[curses_pad]] for fixed-width columns.
- `COLS` should not be more than the columns left on the row: curses would wrap the rest to the next row.
- The tab is shown as `?`: expand tabs first if your text has them, as [[Application - view]] does.
- Ending with `…` when cut: [[curses_addn_dots]]. Keeping the end (paths): [[curses_addn_tail]]. Scrolling sideways, or a text with a length instead of a NUL: [[curses_addspan]].
- To count the columns without drawing, [[str_width]] (it counts control characters as 0).

## Under the hood
```nasm
    ; rdi = TEXT, rsi = COLS
    call nk_curses_addn                 ; lib/curses.asm: nk_curses_addspan(TEXT, -1, 0, COLS)
```
Each character is decoded with [[utf8_decode]] and measured with [[char_width]], then drawn with `addnstr` (its bytes) or `addnstr "?"`.

## See also
- [[curses_addn_dots]], [[curses_addn_tail]], [[curses_addspan]], [[curses_pad]], [[curses_fill]], [[curses_print]], [[char_width]], [[ncurses.inc]]
