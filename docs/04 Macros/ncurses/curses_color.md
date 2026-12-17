---
tags: [macro, layer/ncurses]
layer: "[[ncurses.inc]]"
---
# curses_color

Define color pair N: a foreground and background color that `COLOR_PAIR(N)` then switches on (with `ccall attron`). A thin wrapper for `init_pair`.

## Syntax
```nasm
curses_color N, FOREGROUND, BACKGROUND
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `N` | pair number, 1 to 255 (0 is the terminal's default and cannot be changed) | register, immediate |
| `FOREGROUND`, `BACKGROUND` | `COLOR_BLACK` … `COLOR_WHITE` (0–7), or `COLOR_DEFAULT` (-1): the terminal's own color | register, immediate |

## Result
- `eax` = 0 (`OK`), or -1 (`ERR`) if the terminal has no colors or N is out of range: `init_pair`'s C `int`, so test `eax` (the upper half of `rax` is undefined).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers (xmm0–xmm15), flags (it calls C functions)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; c_color.asm - curses_color: define color pairs, then draw with them
%include "ncurses.inc"

section .text
global main
cfunc main
    curses_start
    curses_color 1, COLOR_GREEN, COLOR_DEFAULT  ; green on the usual background
    curses_color 2, COLOR_BLACK, COLOR_YELLOW
    ccall attron, COLOR_PAIR(1) | A_BOLD
    mvprint 0, 0, "bold green"
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    ccall attron, COLOR_PAIR(2)
    mvprint 1, 0, " black on yellow "
    ccall attroff, COLOR_PAIR(2)
    mvprint 2, 0, "normal again"
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux):
```text
bold green
 black on yellow
normal again
```
(here shown without colors: the first line is bold green, the second black on yellow).

## Notes
- Needs [[curses_start]] first (it switches colors on). On a terminal without colors the pairs do nothing and the text stays plain; attributes such as `A_BOLD` and `A_REVERSE` still work, so programs can use them for anything that must be visible everywhere.
- `COLOR_DEFAULT` works because [[curses_start]] calls `use_default_colors`: a transparent terminal stays transparent.
- Pair numbers and attribute bits combine at assembly time: `ccall attron, COLOR_PAIR(2) | A_BOLD`. The constants are in [[ncurses Constants]].

## Under the hood
```nasm
    ccall init_pair, N, FOREGROUND, BACKGROUND
```

## See also
- [[curses_start]], [[mvprint]], [[ncurses Constants]], [[ncurses.inc]]
