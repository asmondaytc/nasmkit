---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_key

Wait for the next key and return it in `rax`, sign-extended so that `ERR` (-1) compares correctly with `.if rax == ERR`.

## Syntax
```nasm
curses_key
```

## Parameters
None.

## Result
- `rax` = the key: a character code (`'q'` = 113, Enter = 10, Esc = 27, Backspace = 127 or `KEY_BACKSPACE`), or a `KEY_*` code for arrows, Page Up/Down, Home, End and function keys (`KEY_F(1)`), or `KEY_RESIZE` when the window changed size.
- `rax` = `ERR` (-1) if no key came within the timeout (only with `ccall timeout, MS` or `nodelay`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_key.asm - curses_key: arrows move a marker, q quits
%include "ncurses.inc"

section .text
global main
cfunc main
    curses_start
    ccall curs_set, 0                   ; hide the cursor
    mov r12, 2                          ; row
    mov r13, 10                         ; column
    .while 1
        ccall erase
        mvprint 0, 0, "arrows move, q quits"
        mvprint r12, r13, "@"
        ccall refresh
        curses_key
        .break rax == 'q'
        .if rax == KEY_UP
            dec r12
        .elseif rax == KEY_DOWN
            inc r12
        .elseif rax == KEY_LEFT
            dec r13
        .elseif rax == KEY_RIGHT
            inc r13
        .endif
    .endw
    curses_end
    print "ended at row %d, column %d\n", r12, r13
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text
arrows move, q quits



             @
```
after Down, Down, Right, Right, Right. Then `q`:
```text
ended at row 4, column 13
```

## Notes
- C's `getch` returns an `int` in `eax`; the upper half of `rax` is undefined, so comparing `rax` directly would sometimes fail. `curses_key` sign-extends it for you.
- Arrow keys arrive as `KEY_*` codes because [[curses_start]] turns on `keypad`. UTF-8 characters arrive one byte at a time.
- For a game loop that must not wait, call `ccall timeout, 50` once: `curses_key` then returns `ERR` after 50 ms without a key.
- `KEY_RESIZE`: redraw everything with the new [[curses_size]].

## Under the hood
```nasm
    call nk_curses_key                  ; getch, then movsxd rax, eax
```

## See also
- [[curses_start]], [[curses_size]], [[ncurses Constants]], [[ncurses.inc]]
