---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_addn_tail

Like [[curses_addn]], but a text that does not fit keeps its **end**: `…` and then the last COLS − 1 columns. Made for paths, where the file name at the end matters most.

## Syntax
```nasm
curses_addn_tail TEXT, COLS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TEXT` | a NUL-terminated UTF-8 string | register, label, string literal, `qword [mem]` |
| `COLS` | the most columns to use (0 or less: nothing is drawn) | register, immediate, `qword [mem]` |

## Result
- `rax` = the columns used: the text's width when it fits, else `COLS`.
- The cursor stands after the text.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_addn_tail.asm - curses_addn_tail: a path that keeps its end
%include "ncurses.inc"

cstr path, "/home/ann/projects/nasmkit/apps/view/src/screen.asm"

section .text
global main
cfunc main
    curses_start
    mov rbx, 10
    .while rbx <= 50
        mov r12, rbx
        shr r12, 3                      ; one row per 8 columns more
        mvprint r12, 0, "%2d ", rbx
        curses_addn_tail path, rbx
        curses_print "|"
        add rbx, 8
    .endw
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text

10 …creen.asm|
18 …ew/src/screen.asm|
26 …/apps/view/src/screen.asm|
34 …/nasmkit/apps/view/src/screen.asm|
42 …projects/nasmkit/apps/view/src/screen.asm|
50 …ome/ann/projects/nasmkit/apps/view/src/screen.asm|
```

## Notes
- UTF-8 aware: each character takes the columns [[char_width]] gives it (CJK characters and most emoji 2, combining accents 0, drawn with the character before them); control characters (a tab too) and broken UTF-8 show as `?`.
- When the cut falls in the middle of a wide character, its visible half is a space after the `…` (`… 本語`).
- The `…` is U+2026: the terminal must use a UTF-8 locale.

## Under the hood
```nasm
    ; rdi = TEXT, rsi = COLS
    call nk_curses_addn_tail            ; lib/curses.asm
```
It measures the text; when it is too wide it writes `…` and calls `nk_curses_addspan(TEXT, -1, width − (COLS − 1), COLS − 1)`: the front is skipped like a line scrolled sideways.

## See also
- [[curses_addn]], [[curses_addn_dots]], [[curses_addspan]], [[path_base]], [[ncurses.inc]]
