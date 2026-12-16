---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_size

The size of the terminal window: rows in `rax`, columns in `rdx`.

## Syntax
```nasm
curses_size
```

## Parameters
None.

## Result
- `rax` = number of rows (`LINES`), `rdx` = number of columns (`COLS`).

## Registers
- **Clobbers:** rax, rdx
- **Preserves:** everything else

## Example
```nasm
; c_size.asm - curses_size: center a message in the window
%include "ncurses.inc"

cstr msg, "centered"                    ; 8 characters

section .text
global main
cfunc main
    curses_start
    curses_size                         ; rax = rows, rdx = columns
    mov r14, rax
    mov r15, rdx
    shr rax, 1
    mov r12, rax                        ; middle row
    sub rdx, 8
    shr rdx, 1
    mov r13, rdx                        ; column so the text is centered
    mvprint r12, r13, "%s", msg
    mvprint 0, 0, "the window is %d x %d", r14, r15
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text
the window is 24 x 80











                                    centered
```
(in an 80×24 terminal).

## Notes
- `LINES` and `COLS` are C `int` variables in the ncurses library: 4 bytes. Reading them as `qword [LINES]` takes 4 bytes of something else too; `curses_size` reads them correctly (`movsxd`).
- They change when the window is resized; [[curses_key]] then returns `KEY_RESIZE`. Call `curses_size` again before redrawing.

## Under the hood
```nasm
    movsxd rax, dword [LINES]
    movsxd rdx, dword [COLS]
```

## See also
- [[curses_key]], [[mvprint]], [[ncurses.inc]]
