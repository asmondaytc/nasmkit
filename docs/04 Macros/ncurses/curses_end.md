---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_end

Leave curses mode: the normal screen and terminal settings come back. The counterpart of [[curses_start]].

## Syntax
```nasm
curses_end
```

## Parameters
None.

## Result
- `rax` = 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_start.asm - curses_start / curses_end: the usual setup in one line
%include "ncurses.inc"

section .text
global main
cfunc main
    curses_start                        ; rax = stdscr
    mvprint 1, 2, "curses is on: no echo, keys at once, colors ready"
    mvprint 2, 2, "press a key"
    ccall refresh
    curses_key
    mov rbx, rax
    curses_end                          ; the normal screen is back
    print "you pressed %d\n", rbx
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text
  curses is on: no echo, keys at once, colors ready
  press a key
```
After `curses_end` the program can print normally again:
```text
you pressed 120
```

## Notes
- It calls `endwin` (only if curses is still active, so calling it twice is harmless) and removes the exit hook that [[curses_start]] installed.
- To show curses again after `curses_end`, call `ccall refresh`; ncurses restores the screen.
- Output from [[print]] and the other print macros goes straight to the terminal and does not mix with curses drawing: print after `curses_end`, or use [[mvprint]] while curses is on.

## Under the hood
```nasm
    call nk_curses_end                  ; endwin, exit hook removed
```

## See also
- [[curses_start]], [[ncurses.inc]]
