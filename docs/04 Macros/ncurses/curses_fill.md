---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_fill

Write spaces from the cursor to the right edge of the window, in the current attributes: a selection bar, a status line, a colored header. After text that already reached the right edge it writes nothing.

## Syntax
```nasm
curses_fill
```

## Parameters
None.

## Result
- `rax` = the spaces written.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_fill.asm - curses_fill: a selection bar and a status line
%include "ncurses.inc"

cstr n1, "first item"
cstr n2, "second item"
cstr n3, "third item"

section .data
items: dq n1, n2, n3, 0

section .text
global main
cfunc main
    curses_start
    curses_color 1, COLOR_BLACK, COLOR_CYAN
    xor ebx, ebx
    .while qword [items + rbx*8] != 0
        .if rbx == 1                    ; the selected item
            ccall attron, A_REVERSE
        .endif
        ccall move, rbx, 0
        curses_print " %s", qword [items + rbx*8]
        curses_fill                     ; the bar to the right edge
        ccall attroff, A_REVERSE
        inc rbx
    .endw
    curses_size                         ; the last row: a status line
    lea r12, [rax - 1]
    mov r13, rdx
    ccall attron, COLOR_PAIR(1)
    ccall move, r12, 0
    curses_addn " 3 items  q quit", r13
    curses_fill
    mov r14, rax
    ccall attroff, COLOR_PAIR(1)
    mvprint 4, 0, "the status line was filled with %d spaces", r14
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux; `second item` is a reverse bar across the whole row, the last row is black on cyan from edge to edge):
```text
 first item
 second item
 third item

the status line was filled with 64 spaces




















 3 items  q quit
```

## Notes
- **Why not `clrtoeol`?** It clears with the window's background, not with the attributes you set with `attron`, so the bar would stop where the text stops.
- **Text that ends exactly at the right edge:** curses moves the cursor to the start of the next row then (or leaves it in the bottom right corner). A plain "spaces up to the edge" would fill the whole next row, or overwrite the last character. `curses_fill` knows: the kit's drawing macros ([[curses_addn]] and its variants, [[curses_pad]], [[curses_print]], [[mvprint]]) remember where the cursor stood when they reached the edge, and `curses_fill` writes nothing there. (If you `move` to the start of the row below such a row yourself, draw something first, or use [[curses_pad]] with the window's width.)
- It works on `stdscr`; the width comes from `getmaxx`, so it follows resizes.

## Under the hood
```nasm
    call nk_curses_fill                 ; lib/curses.asm
```
`getmaxx − getcurx` spaces through `nk_curses_pad`, unless the cursor stands where the last drawing reached the edge.

## See also
- [[curses_pad]], [[curses_addn]], [[curses_addn_dots]], [[curses_color]], [[ncurses.inc]]
