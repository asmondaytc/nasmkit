---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_addn_dots

Like [[curses_addn]], but a text that does not fit ends in `…`: as many whole characters as fit in COLS − 1 columns, then the `…` (one column). A text that fits is drawn as it is.

## Syntax
```nasm
curses_addn_dots TEXT, COLS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TEXT` | a NUL-terminated UTF-8 string | register, label, string literal, `qword [mem]` |
| `COLS` | the most columns to use (0 or less: nothing is drawn) | register, immediate, `qword [mem]` |

## Result
- `rax` = the columns used: the text's width when it fits, else `COLS` (if a wide character left one column free before the `…`, a space follows the `…`).
- The cursor stands after what was drawn.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_addn_dots.asm - curses_addn_dots: names cut with "…"
%include "ncurses.inc"

cstr n1, "short"
cstr n2, "a much longer name"
cstr n3, "日本語のファイル"
cstr n4, "exactly 11!"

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
        curses_addn_dots qword [names + rbx*8], 11
        mov r12, rax
        mov r13, 11
        sub r13, r12
        curses_pad r13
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
|a much lon…| 11 columns
|日本語のフ…| 11 columns
|exactly 11!| 11 columns
```

## Notes
- UTF-8 aware: each character takes the columns [[char_width]] gives it (CJK characters and most emoji 2, combining accents 0, drawn with the character before them); control characters (a tab too) and broken UTF-8 show as `?`.
- The `…` is U+2026, written as UTF-8: the terminal must use a UTF-8 locale ([[curses_start]] calls `setlocale`, so with `LANG=…UTF-8` it works).
- Combining accents of the last character that fits are kept.
- Good for status lines and messages: `curses_addn_dots TEXT, COLS` then [[curses_fill]].

## Under the hood
```nasm
    ; rdi = TEXT, rsi = COLS
    call nk_curses_addn_dots            ; lib/curses.asm
```
It measures the text first; when it is too wide, it finds the bytes that fit in COLS − 1 columns, draws them with `nk_curses_addspan`, then the `…` and the space left.

## See also
- [[curses_addn]], [[curses_addn_tail]], [[curses_fill]], [[ncurses.inc]]
