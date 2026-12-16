---
tags: [example, layer/ncurses, layer/ccall]
source: examples/curses_demo.asm
---
# Example - curses_demo

Move an `@` around the terminal with the arrow keys, using the ncurses library. `q` quits. This is the first example that uses C libraries: it defines `main` instead of `_start` and calls C functions with [[ccall]].

**Shows:** a `main` program linked by `gcc`, [[cfunc]] / [[cret]], [[ccall]] with registers, constants and `qword [mem]` arguments, the `stdscr` data symbol, [[cstr]], colour pairs and attributes from [[ncurses.inc]], `KEY_*` codes.

## Build and run

```sh
make run-curses_demo
# or
tools/nkbuild examples/curses_demo.asm && examples/build/curses_demo
```

`nkbuild` sees `%include "ncurses.inc"` and links with `gcc -no-pie ... -lncursesw -ltinfo` ([[Building with nkbuild#Linking rules]]). Run it in a real terminal (or F5 in Lite XL).

```text
nasmkit + ncurses: arrow keys move, q quits      <- yellow on blue, bold




          @                                      <- green; moves with the arrows
```

Captured run, pressing Down, Right, q (`cat -v` shows escape bytes as `^[`; ncurses puts the terminal in "application cursor" mode, so the arrow keys send `ESC O B` rather than `ESC [ B`):

```sh
(sleep 0.5; printf '\033OB'; sleep 0.2; printf '\033OC'; sleep 0.2; printf 'q') \
  | TERM=xterm script -qfec examples/build/curses_demo /dev/null | cat -v
```
```text
^[[?1049h^[[22;0;0t^[[1;24r^[(B^[[m^[[4l^[[?7h^[[?25l^[[?1h^[=^[[39;49m^[[39;49m^[[37m^[[40m^[[H^[[2J^[(B^[[0;1m^[[33m^[[44mnasmkit + ncurses: arrow keys move, q quits^[[6;11H^[[32m^[[40m@^[(B^[[m^[[39;49m^[[37m^[[40m^M^[[2d^[[L^[[7;12H^M^[[7;11H ^[(B^[[0;1m^[[32m^[[40m@^[(B^[[m^[[39;49m^[[37m^[[40m^[[39;49m^M^[[24d^[[K^[[24;1H^[[?12l^[[?25h^[[?1049l^[[23;0;0t^M^[[?1l^[>
```

The `@` starts at row 5, column 10 (0-based: the terminal's 6;11) and is drawn again at 7;11 after Down.

## The source

```nasm
; curses_demo.asm - move an @ around with the arrow keys using ncurses.
; Uses libc + ncurses, so it defines main and is linked by gcc. q quits.

%include "ncurses.inc"

section .rodata
cstr title,  "nasmkit + ncurses: arrow keys move, q quits"
cstr player, "@"
cstr blank,  " "

section .data
row: dq 5
col: dq 10

section .text
global main

cfunc main
    ccall initscr
    ccall cbreak
    ccall noecho
    ccall curs_set, 0
    ccall keypad, qword [stdscr], TRUE

    ccall has_colors
    test al, al                     ; a C bool: only al is set
    jz .no_color
    ccall start_color
    ccall init_pair, 1, COLOR_YELLOW, COLOR_BLUE
    ccall init_pair, 2, COLOR_GREEN, COLOR_BLACK
.no_color:

    ccall attron, COLOR_PAIR(1) | A_BOLD
    ccall mvaddstr, 0, 0, title
    ccall attroff, COLOR_PAIR(1) | A_BOLD

.loop:
    ccall attron, COLOR_PAIR(2) | A_BOLD
    ccall mvaddstr, qword [row], qword [col], player
    ccall attroff, COLOR_PAIR(2) | A_BOLD
    ccall refresh

    ccall getch
    mov r12d, eax
    ccall mvaddstr, qword [row], qword [col], blank   ; erase old position

    cmp r12d, 'q'
    je .done
    cmp r12d, ERR
    je .done
    cmp r12d, KEY_UP
    je .up
    cmp r12d, KEY_DOWN
    je .down
    cmp r12d, KEY_LEFT
    je .left
    cmp r12d, KEY_RIGHT
    je .right
    jmp .loop
.up:
    cmp qword [row], 1
    jbe .loop
    dec qword [row]
    jmp .loop
.down:
    inc qword [row]
    jmp .loop
.left:
    cmp qword [col], 0
    je .loop
    dec qword [col]
    jmp .loop
.right:
    inc qword [col]
    jmp .loop

.done:
    ccall endwin
    xor eax, eax                ; return 0
cret
```

## Walkthrough

### Strings for C
```nasm
cstr title,  "nasmkit + ncurses: arrow keys move, q quits"
```
C functions expect NUL-terminated strings. [[cstr]] puts the text and a trailing 0 byte in `.rodata` (from any section: it switches back afterwards) and also defines `title_len`. See [[Strings - Length vs NUL-terminated]].

### main and cfunc
`global main` tells `nkbuild` to link with `gcc`, so the C runtime starts first and then calls `main` like any C function ([[Program Entry - _start vs main]]). [[cfunc]] `main` emits the label and a prologue that saves `rbp`, `rbx` and `r12`-`r15`; [[cret]] restores them and returns. Inside, `r12`-`r15` and `rbx` are free to use and survive every C call. The value in `eax` at `cret` is `main`'s return value, the exit status.

### ccall
```nasm
    ccall curs_set, 0
    ccall keypad, qword [stdscr], TRUE
```
[[ccall]] `FUNC, args...` loads up to six arguments into `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, aligns the stack to 16 bytes and calls the function ([[Stack Alignment]]). `stdscr` is a *variable* inside ncurses that holds a `WINDOW*`, so the pointer is `qword [stdscr]`, not `stdscr` itself. `TRUE` comes from [[ccall.inc]].

### Initialisation
`initscr` starts curses mode, `cbreak` delivers keys without waiting for Enter, `noecho` stops typed keys from being printed, `curs_set 0` hides the cursor, and `keypad` makes `getch` translate arrow-key escape sequences into single `KEY_*` codes.

### Colours
`has_colors` returns a C `bool`, which is one byte: only `al` is set, and the rest of `rax` can hold anything, so `test al, al` checks it (`test eax, eax` would sometimes see garbage and think colors are there). A colour pair is a foreground/background combination with a number; `COLOR_PAIR(n)` turns the number into attribute bits, which combine with `A_BOLD` using `|` at assembly time. The constants are in [[ncurses Constants]].

### Drawing
`mvaddstr row, col, str` moves and writes into ncurses' copy of the screen; nothing appears until `refresh`. Rows and columns are 0-based here, unlike [[term_goto]].

### Keys
`getch` waits for a key and returns it in `eax`: a character code, or a `KEY_*` value (`KEY_UP` is octal 0403) for special keys. The code goes into `r12d`, which the following `ccall` leaves alone; `eax` would not survive it. `ERR` (-1) means input ended.

### Leaving
`endwin` restores the terminal. Always call it before the program exits, or the shell is left in curses mode.

## Things to try

1. Stop the `@` at the bottom and right edges. `LINES` and `COLS` are `int` variables in ncurses: compare with `dword [LINES]` (use `movsxd rax, dword [LINES]` to get a 64-bit value).
2. Leave a trail: do not erase the old position, and use a different colour pair for the trail.
3. Show the position with `mvprintw`: `ccall mvprintw, 1, 0, fmt, qword [row], qword [col]` with `cstr fmt, "row %ld col %ld"`. `ccall` zeroes `al`, so variadic functions work.
4. Make it move by itself: `ccall timeout, 100` makes `getch` return `ERR` after 100 ms with no key. Then `ERR` must no longer mean "quit".
5. Compare with [[Example - ansi_demo]], which does the same kind of thing with no libraries at all.

## See also
- [[ncurses.inc]]
- [[ccall]], [[cfunc]]
- [[Example - gtk_hello]]: the next step up, a GUI
- [[Recipe - Interactive Terminal Program]]
- [[Recipe - Call Any C Function]]
