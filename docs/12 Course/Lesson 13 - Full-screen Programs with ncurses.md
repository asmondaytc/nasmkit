---
tags: [course, lesson]
---
# Lesson 13 - Full-screen Programs with ncurses

**Goal:** write programs that own the whole terminal: text placed anywhere, colors, menus and lists driven by the arrow keys, and a screen that comes back cleanly however the program ends. This is the way to write tools such as editors, file viewers and dashboards.

**You need:** [[Lesson 10 - The Terminal]] (keys and escape codes; ncurses does those for you) and [[Lesson 11 - Calling C and Floating Point]] (`main`, [[ccall]]).

The programs are in `course/13-ncurses/`. Each comes with a `.keys` file and a `.screen` file: `make test` runs the program in a private tmux terminal (80×24), sends the keys, and compares the screen. You can do the same: `tests/tmux_screen.sh course/13-ncurses/menu.keys course/13-ncurses/build/menu`.

## Why a library?

In lesson 10 you drew with escape codes yourself. That works, but a real full-screen program needs more: which escape codes does *this* terminal understand, what is its size and what happens when it changes, which byte sequence is the Up arrow, how to redraw only what changed so the screen does not flicker. **ncurses** answers all of that. It keeps a copy of the screen in memory; you draw into the copy, and `refresh` sends the terminal only the differences.

ncurses is a C library, so an ncurses program has `main` (not `_start`) and calls its functions with [[ccall]]. nkbuild sees `%include "ncurses.inc"` and links it ([[Building with nkbuild#Linking rules]]). [[ncurses.inc]] adds nasmkit helpers for what every program needs: this lesson uses the six basic ones (start, end, print at a position, colors, keys, the size); the others draw text cut to a number of columns.

## 1. Hello, full screen

```nasm
; hello.asm - lesson 13: the smallest full-screen program
; curses_start takes over the terminal; mvprint writes at a row and column;
; nothing shows until refresh; curses_end gives the terminal back.

%include "ncurses.inc"

section .text
global main

cfunc main
    curses_start
    mvprint 0, 0, "Hello, full screen!"
    mvprint 2, 4, "row 2, column 4"
    mvprint 10, 30, "press any key"
    ccall refresh                       ; now it appears
    curses_key                          ; wait; rax = the key
    mov rbx, rax                        ; keep it: curses_end changes rax
    curses_end
    print "you pressed key %d\n", rbx
    xor eax, eax
    cret
```

The screen while it waits, then after pressing `x`:

```text
Hello, full screen!

    row 2, column 4


                              press any key
----
you pressed key 120
[exit 0]
```

Step by step:

- [[cfunc]] `main` ... [[cret]] is the C-callable form of a function: like `proc main` in lesson 11, but it saves `rbx` and `r12`–`r15` itself, so the body may use them freely. Return the exit status in `eax` before `cret`.
- [[curses_start]] switches the terminal to curses mode: the program gets its own screen (the old contents come back at the end), typed keys are not shown, and each key arrives at once, without Enter.
- [[mvprint]] `ROW, COL, FORMAT, ...` writes text at a position. Rows count from 0 at the top, columns from 0 at the left. The format is the one [[print]] uses (`%d`, `%s`, `%x`, widths...).
- **Nothing appears until `refresh`.** All drawing goes into ncurses' copy of the screen.
- [[curses_key]] waits for a key and returns it in `rax`.
- [[curses_end]] gives the terminal back. Ordinary [[print]] works again afterwards. Do not use `print` while curses is on: its output would go around ncurses and be overwritten.

**Save values in rbx and r12–r15.** `curses_end`, `mvprint` and every `ccall` overwrite rax, rcx, rdx, rsi, rdi and r8–r11, exactly as the print macros do.

If the program stops with [[die]] or [[fail]], or crashes with a [[crash_report]], the terminal is given back first, so the message is readable. Try it: put `fail "stopped"` before `curses_end`.

## 2. A menu

A menu is a loop: draw everything, wait for a key, change the state, draw again.

```nasm
; menu.asm - lesson 13: a menu chosen with the arrow keys
; The selected line is drawn in reverse video (A_REVERSE); Up/Down move
; the selection, Enter picks it, q quits without a choice.

%include "ncurses.inc"

%define ITEMS 4

section .rodata
cstr item0, "New game"
cstr item1, "Load game"
cstr item2, "Options"
cstr item3, "Quit"
items: dq item0, item1, item2, item3    ; a table of string addresses

section .text
global main

cfunc main
    curses_start
    ccall curs_set, 0                   ; hide the cursor
    xor r12d, r12d                      ; selected item
    .while 1
        ccall erase
        mvprint 1, 2, "Choose with the arrows, Enter to pick:"
        xor ebx, ebx
        .while rbx < ITEMS
            .if rbx == r12
                ccall attron, A_REVERSE
            .endif
            lea r13, [rbx + 3]          ; row
            mvprint r13, 4, " %s ", qword [items + rbx*8]
            ccall attroff, A_REVERSE
            inc rbx
        .endw
        ccall refresh
        curses_key
        .if rax == KEY_UP
            .if r12 > 0
                dec r12
            .endif
        .elseif rax == KEY_DOWN
            .if r12 < ITEMS - 1
                inc r12
            .endif
        .elseif rax == 10               ; Enter
            .break
        .elseif rax == 'q'
            mov r12, -1
            .break
        .endif
    .endw
    curses_end
    .if r12 < 0
        print "no choice\n"
    .else
        print "you chose: %s\n", qword [items + r12*8]
    .endif
    xor eax, eax
    cret
```

After Down, Down (the third line, `Options`, is shown in reverse video):

```text

  Choose with the arrows, Enter to pick:

     New game
     Load game
     Options
     Quit
----
you chose: Load game
[exit 0]
```

(Then Up and Enter chose `Load game`.)

- **Redraw everything each time.** `erase` clears ncurses' copy; the loop draws the whole menu again. That sounds slow, but `refresh` compares the copy with what is on the terminal and sends only the changes.
- **Attributes** change how text is drawn: `ccall attron, A_REVERSE` before, `ccall attroff, A_REVERSE` after. Others: `A_BOLD`, `A_UNDERLINE`, `A_DIM` ([[ncurses Constants]]). Calling `attroff` for an attribute that is not on is harmless, which keeps the loop simple.
- **Keys:** arrows arrive as `KEY_UP`, `KEY_DOWN`, `KEY_LEFT`, `KEY_RIGHT`; Enter is 10; letters are their character codes, so `.if rax == 'q'` works.
- **A table of strings:** `items: dq item0, item1, ...` holds addresses; `qword [items + rbx*8]` is the address of item `rbx` ([[Lesson 05 - Arrays and Strings]]).

## 3. Colors and frames

```nasm
; colors.asm - lesson 13: color pairs, attributes and a box
; A color pair is a foreground + background with a number; COLOR_PAIR(n)
; turns it into attribute bits that attron switches on.

%include "ncurses.inc"

section .text
global main

cfunc main
    curses_start
    curses_color 1, COLOR_GREEN, COLOR_DEFAULT
    curses_color 2, COLOR_WHITE, COLOR_RED
    curses_color 3, COLOR_BLACK, COLOR_GREEN
    ccall box, qword [stdscr], 0, 0     ; a frame round the whole window
    mvprint 0, 2, " colors.asm "        ; a title on the frame
    ccall attron, COLOR_PAIR(1) | A_BOLD
    mvprint 2, 3, "bold green"
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    ccall attron, COLOR_PAIR(2)
    mvprint 3, 3, " white on red "
    ccall attroff, COLOR_PAIR(2)
    ccall attron, COLOR_PAIR(3) | A_UNDERLINE
    mvprint 4, 3, "underlined, black on green"
    ccall attroff, COLOR_PAIR(3) | A_UNDERLINE
    mvprint 6, 3, "plain text, then any key"
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```

```text
┌─ colors.asm ─────────────────────────────────────────────────────────────────┐
│                                                                              │
│  bold green                                                                  │
│   white on red                                                               │
│  underlined, black on green                                                  │
│                                                                              │
│  plain text, then any key                                                    │
│                                                                              │
│                                                                              │
│ ...                                                                          │
```

- Colors come in **pairs**: [[curses_color]] `N, FOREGROUND, BACKGROUND` defines pair N (1–255). `COLOR_PAIR(N)` turns the number into attribute bits, which combine with the others with `|` when the program is assembled: `COLOR_PAIR(1) | A_BOLD`.
- `COLOR_DEFAULT` is the terminal's own color, so a dark or transparent terminal stays as it is.
- `box` draws a frame round a window: `[stdscr]` is the whole screen. The `0, 0` arguments ask for the normal line characters.

A terminal without colors ignores the pairs and keeps the attributes, so use reverse video or bold for anything that must be visible everywhere (the menu's selection, for example).

## Exercises

1. **Centered.** Show `Hello, centered!` in the middle of the window, and the window's size (`80x24`) in the bottom-right corner. Any key quits. Use [[curses_size]] (rows in `rax`, columns in `rdx`).
2. **Counter.** Show a number, starting at 0. `+` adds one, `-` subtracts one; the number is green when it is 0 or more and red when it is negative. `q` quits, and the program then prints `final value: N`.
3. **Progress bar.** Draw a bar of 20 cells: filled cells in color, empty ones as dots, and the percentage after it (`[          ..........]  50%`). Right fills a cell, Left empties one; `q` quits.
4. **A long list.** Show `item 1` … `item 30` in a window of 24 rows, with the selected item in reverse video. Up and Down move the selection, and the list scrolls so the selection is always visible. The last row shows the keys. Enter prints `you chose item N` after leaving curses; `q` quits.

## Solutions

### 1. Centered

```nasm
; sol1_center.asm - lesson 13, exercise 1: a message in the middle of the
; window, and the window's size in the bottom-right corner

%include "ncurses.inc"

%define MSG_LEN 16                      ; "Hello, centered!"

section .text
global main

cfunc main
    curses_start
    curses_size                         ; rax = rows, rdx = columns
    mov r12, rax
    mov r13, rdx
    ; middle: row = rows / 2, column = (columns - length) / 2
    mov rbx, r12
    shr rbx, 1
    mov r14, r13
    sub r14, MSG_LEN
    shr r14, 1
    mvprint rbx, r14, "Hello, centered!"
    ; bottom right: "80x24" is 5 characters; last row, column - 5
    lea rbx, [r12 - 1]
    lea r14, [r13 - 5]
    mvprint rbx, r14, "%dx%d", r13, r12
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```

```text


                                Hello, centered!


                                                                           80x24
----
[exit 0]
```

The middle row is `rows / 2`; a text of length L starts at column `(columns - L) / 2`. `shr reg, 1` halves an unsigned number. The size text has 5 characters in an 80×24 window, so it starts at column `columns - 5` on the last row (`rows - 1`). A program that should handle any size would format it first with [[sprint]] and use the length that returns.

### 2. Counter

```nasm
; sol2_counter.asm - lesson 13, exercise 2: + and - change a number shown
; in green (0 or more) or red (below 0); q quits and prints the final value

%include "ncurses.inc"

section .text
global main

cfunc main
    curses_start
    ccall curs_set, 0
    curses_color 1, COLOR_GREEN, COLOR_DEFAULT
    curses_color 2, COLOR_RED, COLOR_DEFAULT
    xor r12d, r12d                      ; the counter
    .while 1
        ccall erase
        mvprint 0, 0, "+ and - change the number, q quits"
        mov rbx, COLOR_PAIR(1) | A_BOLD
        .if r12 < 0
            mov rbx, COLOR_PAIR(2) | A_BOLD
        .endif
        ccall attron, rbx
        mvprint 2, 4, "%5d", r12
        ccall attroff, rbx
        ccall refresh
        curses_key
        .if rax == '+'
            inc r12
        .elseif rax == '-'
            dec r12
        .elseif rax == 'q'
            .break
        .endif
    .endw
    curses_end
    print "final value: %d\n", r12
    xor eax, eax
    cret
```

After `+ + +`, then after five times `-` (shown with its color codes: bold red):

```text
+ and - change the number, q quits

        3
----
+ and - change the number, q quits

    ^[[1m^[[31m   -2^[[0m





















----
final value: -2
[exit 0]
```

The attribute is chosen in a register (`mov rbx, COLOR_PAIR(1) | A_BOLD`, replaced when the number is negative) and passed to both `attron` and `attroff`: one drawing line serves both colors. `%5d` keeps the number's right edge in the same column whatever its length.

### 3. Progress bar

```nasm
; sol3_bar.asm - lesson 13, exercise 3: a progress bar of 20 cells that
; Right fills and Left empties, with the percentage after it

%include "ncurses.inc"

%define CELLS 20

section .text
global main

cfunc main
    curses_start
    ccall curs_set, 0
    curses_color 1, COLOR_BLACK, COLOR_GREEN
    mov r12, 5                          ; filled cells
    .while 1
        ccall erase
        mvprint 0, 0, "Left / Right change the bar, q quits"
        mvprint 2, 0, "["
        ; filled part in color, the rest as dots
        ccall attron, COLOR_PAIR(1)
        xor ebx, ebx
        .while rbx < r12
            lea r13, [rbx + 1]
            mvprint 2, r13, " "
            inc rbx
        .endw
        ccall attroff, COLOR_PAIR(1)
        .while rbx < CELLS
            lea r13, [rbx + 1]
            mvprint 2, r13, "."
            inc rbx
        .endw
        imul rax, r12, 100 / CELLS      ; percent
        mvprint 2, CELLS + 1, "] %3d%%", rax
        ccall refresh
        curses_key
        .if rax == KEY_RIGHT
            .if r12 < CELLS
                inc r12
            .endif
        .elseif rax == KEY_LEFT
            .if r12 > 0
                dec r12
            .endif
        .elseif rax == 'q'
            .break
        .endif
    .endw
    curses_end
    xor eax, eax
    cret
```

After five times Right, then once Left:

```text
Left / Right change the bar, q quits

[          ..........]  50%
----
Left / Right change the bar, q quits

[         ...........]  45%
----
[exit 0]
```

(The filled cells are spaces with a green background.) Each cell is drawn with its own [[mvprint]] at column `cell + 1`, after the `[`. The percentage is `cells × 100 / 20 = cells × 5`; the assembler computes `100 / CELLS`, so the program only multiplies. `%%` prints a percent sign.

### 4. A long list

```nasm
; sol4_list.asm - lesson 13, exercise 4: a list longer than the window.
; Up/Down move the selection; the list scrolls so the selection stays
; visible; Enter prints the chosen item, q quits.

%include "ncurses.inc"

%define ITEMS 30

section .text
global main

cfunc main
    curses_start
    ccall curs_set, 0
    xor r12d, r12d                      ; selected item (0-based)
    xor r13d, r13d                      ; first item shown
    .while 1
        curses_size
        lea r14, [rax - 1]              ; rows for the list (last row: help)
        ; keep the selection on screen
        .if r12 < r13
            mov r13, r12
        .endif
        mov rax, r13
        add rax, r14
        .if r12 >= rax
            mov r13, r12
            sub r13, r14
            inc r13
        .endif
        ccall erase
        xor ebx, ebx                    ; screen row
        .while rbx < r14
            lea r15, [r13 + rbx]        ; item on this row
            .break r15 >= ITEMS
            .if r15 == r12
                ccall attron, A_REVERSE
            .endif
            inc r15                     ; items are numbered from 1
            mvprint rbx, 0, " item %2d ", r15
            ccall attroff, A_REVERSE
            inc rbx
        .endw
        mvprint r14, 0, "Up/Down move, Enter chooses, q quits"
        ccall refresh
        curses_key
        .if rax == KEY_UP
            .if r12 > 0
                dec r12
            .endif
        .elseif rax == KEY_DOWN
            .if r12 < ITEMS - 1
                inc r12
            .endif
        .elseif rax == 10
            .break
        .elseif rax == 'q'
            mov r12, -1
            .break
        .endif
    .endw
    curses_end
    .if r12 >= 0
        inc r12
        print "you chose item %d\n", r12
    .endif
    xor eax, eax
    cret
```

After 25 times Down the selection (`item 26`, in reverse video) is on the last list row:

```text
 item  4
 item  5
 item  6
 item  7
 item  8
 item  9
 item 10
 item 11
 item 12
 item 13
 item 14
 item 15
 item 16
 item 17
 item 18
 item 19
 item 20
 item 21
 item 22
 item 23
 item 24
 item 25
 item 26
Up/Down move, Enter chooses, q quits
----
you chose item 26
[exit 0]
```

Two numbers describe the view: the selected item (`r12`) and the first item shown (`r13`). Before drawing, the program moves the view if the selection left it: above the top, the selection becomes the top; at or below `top + rows`, the top moves down so the selection is on the last row. The list uses all rows but the last (`curses_size` minus one), so the same program works in a window of any height, and keeps working when the window is resized.

## Going further

- **A complete program:** [[Application - view]] is a file viewer built exactly like this: a key loop, a redraw, a status line, a search prompt, and highlighted matches, in three files.
- **Text that must fit:** [[curses_addn]] `TEXT, COLS` draws at most COLS columns of a text (UTF-8 aware: wide characters count 2), [[curses_addn_dots]] ends a cut text in `…`, [[curses_addn_tail]] keeps the end of a path, and [[curses_fill]] pads with spaces to the right edge, for a selection bar the width of the screen.
- **More ncurses:** [[ncurses.inc]] lists every declared function: windows (`newwin`, `wborder`), timeouts for animation (`ccall timeout, 50` makes [[curses_key]] return `ERR` after 50 ms), the mouse.
- **Without a library:** [[Application - todo]] does the same kind of work with escape codes only ([[term_ansi.inc]]), as in lesson 10.
- **Giving it away:** `nkbuild --static` links ncurses into the program, so it runs on other Linux machines as it is ([[Building with nkbuild#Static linking: programs to give away]]).

Next: [[Lesson 14 - SIMD, Many Numbers at Once]]
