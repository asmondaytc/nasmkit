---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_start

Start a full-screen ncurses program with the usual settings in one line, and make sure the terminal is given back even if the program ends through [[die]], [[fail]], [[quit]] or a crash.

## Syntax
```nasm
curses_start
```

## Parameters
None.

## Result
- `rax` = `stdscr`, the pointer to the whole-screen window (also in the variable `[stdscr]`).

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
After a key (here `x`) the normal screen comes back and the program prints:
```text
you pressed 120
```

## Notes
- **What it does**, in order: `setlocale(LC_ALL, "")` (so UTF-8 text such as `é` or `–` shows as characters), `initscr`, `cbreak` (keys arrive at once, without Enter), `noecho` (typed keys are not shown), `keypad(stdscr, TRUE)` (arrow and function keys come as `KEY_*` codes), and, if the terminal has colors, `start_color` and `use_default_colors` (so [[curses_color]] can use `COLOR_DEFAULT`).
- **The terminal comes back by itself** when the program ends through [[die]], [[fail]], [[quit]], [[or_die]] or a crash with [[crash_report]]: `curses_start` installs `nk_curses_cleanup` as the exit hook, and [[die]] / [[fail]] run it *before* printing their message, so the message stays visible on the normal screen. Ctrl+C is handled by ncurses itself. Returning from `main` without [[curses_end]] still leaves the terminal in curses mode.
- For other settings call ncurses directly afterwards: `ccall curs_set, 0` hides the cursor, `ccall timeout, 100` makes [[curses_key]] wait at most 100 ms, `ccall raw` passes Ctrl+C as a key.

## Under the hood
```nasm
    call nk_curses_start                ; lib/curses.asm
```

## See also
- [[curses_end]], [[curses_key]], [[mvprint]], [[ncurses.inc]], [[Application - view]]
