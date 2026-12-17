---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_pad

Write N spaces at the cursor in the current attributes. With the columns [[curses_addn]] returns, it pads a field to a fixed width, so the next column of a table starts at the same place whatever the text's width.

## Syntax
```nasm
curses_pad N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `N` | how many spaces; 0 or less writes nothing | register, immediate, `qword [mem]` |

## Result
- `rax` = the spaces written (`N`, or 0).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_pad.asm - curses_pad: columns of a table
%include "ncurses.inc"

cstr n1, "nasm"
cstr n2, "日本語"
cstr n3, "lite-xl"

section .data
names: dq n1, n2, n3, 0
sizes: dq 1520, 87, 30411

section .text
global main
cfunc main
    curses_start
    xor ebx, ebx
    .while qword [names + rbx*8] != 0
        ccall move, rbx, 0
        curses_addn qword [names + rbx*8], 10
        mov r12, 10
        sub r12, rax
        curses_pad r12                  ; the name column is 10 wide
        curses_print "%8d bytes", qword [sizes + rbx*8]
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
nasm          1520 bytes
日本語          87 bytes
lite-xl      30411 bytes
```

## Notes
- Unlike `clrtoeol`, the spaces carry the current attributes (a color pair, `A_REVERSE`): a colored field stays colored.
- To pad to the right edge of the window, use [[curses_fill]].

## Under the hood
```nasm
    ; rdi = N
    call nk_curses_pad                  ; lib/curses.asm: addnstr of up to 64 spaces at a time
```

## See also
- [[curses_fill]], [[curses_addn]], [[ncurses.inc]]
