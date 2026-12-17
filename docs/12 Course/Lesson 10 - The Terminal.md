---
tags: [course, lesson]
---
# Lesson 10 - The Terminal

**Goal:** colour and place text with escape codes, read single keys (arrows included) the moment they are pressed, and put it together in an animated Game of Life you can control from the keyboard.

**You need:** [[Lesson 08 - Text In, Text Out]] (print), [[Lesson 06 - Functions and the Stack]] (procs).

The programs are in `course/10-the-terminal/`.

## 1. Escape codes: colour and style

A terminal reads what a program prints and acts on some special sequences instead of showing them. They start with the Escape character (27, written `^[` below) and `[`: `ESC[31m` turns the text red, `ESC[0m` resets everything, `ESC[2J` clears the screen. [[term_ansi.inc]] wraps them as macros: [[term_fg]], [[term_sgr]], [[term_clear]], [[term_goto]] and more.

```nasm
; colors.asm - lesson 10: colour and style with ANSI escape sequences
; Each macro writes a few bytes such as ESC [ 3 1 m; the terminal does the rest.

%include "term_ansi.inc"

section .text
global _start

_start:
    term_bold
    print_lit "Styles:", 10
    term_reset
    print_lit "  "
    term_bold
    print_lit "bold"
    term_reset
    print_lit " "
    term_dim
    print_lit "dim"
    term_reset
    print_lit " "
    term_underline
    print_lit "underline"
    term_reset
    print_lit " "
    term_reverse
    print_lit "reverse"
    term_reset
    print_lit 10
    term_bold
    print_lit "Colours:", 10
    term_reset
    xor r12d, r12d
.next:
    print_lit "  "
    lea rax, [r12 + 30]             ; foreground 30..37
    term_sgr rax
    print_lit "text "
    lea rax, [r12 + 40]             ; background 40..47
    term_sgr rax
    print_lit "     "
    term_reset
    print_lit 10
    inc r12
    cmp r12, 8
    jb .next
    sys_exit 0
```

In a terminal you see the colours. Sent into a file (as the test harness does) the codes are just bytes, which makes them easy to check:

```text
^[[1mStyles:
^[[0m  ^[[1mbold^[[0m ^[[2mdim^[[0m ^[[4munderline^[[0m ^[[7mreverse^[[0m
^[[1mColours:
^[[0m  ^[[30mtext ^[[40m     ^[[0m
  ^[[31mtext ^[[41m     ^[[0m
  ^[[32mtext ^[[42m     ^[[0m
  ^[[33mtext ^[[43m     ^[[0m
  ^[[34mtext ^[[44m     ^[[0m
  ^[[35mtext ^[[45m     ^[[0m
  ^[[36mtext ^[[46m     ^[[0m
  ^[[37mtext ^[[47m     ^[[0m
```

`ESC[7m` swaps text and background colour: a block of spaces in reverse shows as a coloured swatch. [[Terminal Colors]] lists the numbers. A real program should not colour its output when it goes to a file or a pipe; [[is_tty]] `STDOUT` tells (rax = 1 for a terminal), and [[Recipe - Interactive Terminal Program]] shows more.

## 2. Keys one at a time

Normally the terminal collects a whole line, lets the user edit it, and only hands it over on Enter. A game or an editor wants each key at once and without echo: [[term_raw]] switches the terminal to **raw mode**, [[term_restore]] switches back. Forgetting to switch back leaves the user's shell in a strange state, so nasmkit also restores it when the program ends through [[die]], [[fail]] or [[quit]], or is stopped by Ctrl+C (see [[term_cleanup]]).

Special keys arrive as several bytes: the up arrow is `ESC [ A`. [[read_keycode]] reads one key and turns such sequences into single codes (`TK_UP`, `TK_DELETE` …), so a program never parses them itself:

```nasm
; keys.asm - lesson 10: reading single keys
; In raw mode every key arrives at once, without Enter; arrow keys arrive as
; escape sequences, which read_keycode turns into TK_UP and friends.
; Press keys; q quits. (Also works with keys piped in.)

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"

section .text
global _start

; show(code) - describe one key
proc show, code
    mov rax, [code]
    .if rax == TK_UP
        print "up arrow\n"
    .elseif rax == TK_DOWN
        print "down arrow\n"
    .elseif rax == TK_LEFT
        print "left arrow\n"
    .elseif rax == TK_RIGHT
        print "right arrow\n"
    .elseif rax == TK_HOME
        print "Home\n"
    .elseif rax == TK_DELETE
        print "Delete\n"
    .elseif rax == TK_ESC
        print "Esc on its own\n"
    .elseif rax == 10 || rax == 13
        print "Enter\n"
    .elseif rax == 127
        print "Backspace\n"
    .elseif rax u< 32
        add rax, '@'
        print "Ctrl+%c\n", rax
    .else
        print "'%c' (%d)\n", rax, rax
    .endif
endproc

_start:
    term_raw                        ; (does nothing if stdin is not a terminal)
    .while 1
        read_keycode                ; rax = key, or -1 at the end of input
        .break rax == -1 || rax == 'q'
        invoke show, rax
    .endw
    term_restore
    sys_exit 0
```

`term_raw` returns a negative number when stdin is not a terminal. The program then simply reads the keys from the pipe, which is how this run was made, with the bytes of `keys.stdin` (`^A` is Ctrl+A, `^?` is the Backspace byte):

```text
a^[[A^[[B^[[D^[[C^[[3~^[[H^A
^?^[
```

```text
'a' (97)
up arrow
down arrow
left arrow
right arrow
Delete
Home
Ctrl+A
Enter
Backspace
Esc on its own
```

How can a program tell "Esc pressed on its own" from "the start of an arrow key"? Only by time: the bytes of a sequence arrive together, a person pressing Esc then `[` takes much longer. `read_keycode` waits up to 30 milliseconds after an Esc (with [[sys_poll]]) before deciding. That is why a lone Esc must be the **last** byte in a test file: with nothing to wait for, Esc followed at once by another key reads as one Alt+key sequence.

## 3. Game of Life

Conway's Life is a grid of cells, alive or dead. Each generation every cell counts its eight neighbours: a live cell with 2 or 3 live neighbours stays alive, a dead cell with exactly 3 comes alive, everything else dies. From that rule come gliders that walk across the board, oscillators and slow explosions.

`life` has two modes. `life --steps N` prints generation N as text and is what the tests run (`life.args`: `--steps 8`). Without arguments it animates in the terminal: Space pauses, `n` steps one generation, `r` restarts, `q` quits.

```nasm
; life.asm - lesson 10: Conway's Game of Life in the terminal
;   life               watch it: Space pause, n one step, r random, q quit
;   life --steps N     no screen: run N generations, print the result
; A cell is born with exactly 3 live neighbours and survives with 2 or 3.

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "random.inc"
%include "time.inc"

%define W 40
%define H 20

section .bss
cells:  resb W * H              ; this generation: 1 = alive
next:   resb W * H              ; the one being computed
line:   resb W * 2 + 1
gen:    resq 1

section .text
global _start

; alive(x, y) -> rax = 1 if (x, y) is on the board and alive
proc alive, x, y
    mov rax, [x]
    mov rcx, [y]
    .if rax u>= W || rcx u>= H      ; (unsigned: -1 is huge, so also outside)
        return 0
    .endif
    imul rcx, rcx, W
    add rcx, rax
    movzx eax, byte [cells + rcx]
endproc

; neighbours(x, y) -> rax = live cells among the 8 around (x, y)
proc neighbours, x, y
    uses rbx, r12, r13
    xor ebx, ebx                    ; the count
    mov r12, -1                     ; dy
    .while r12 <= 1
        mov r13, -1                 ; dx
        .while r13 <= 1
            .if r12 != 0 || r13 != 0
                mov rax, [x]
                add rax, r13
                mov rcx, [y]
                add rcx, r12
                invoke alive, rax, rcx
                add rbx, rax
            .endif
            inc r13
        .endw
        inc r12
    .endw
    return rbx
endproc

; step() - compute the next generation
proc step
    uses rbx, r12, r13
    xor r12d, r12d                  ; y
    .while r12 < H
        xor ebx, ebx                ; x
        .while rbx < W
            invoke neighbours, rbx, r12
            imul r13, r12, W
            add r13, rbx            ; index
            mov cl, 0
            .if rax == 3
                mov cl, 1                       ; born, or survives
            .elseif rax == 2 && byte [cells + r13] == 1
                mov cl, 1                       ; survives
            .endif
            mov [next + r13], cl
            inc rbx
        .endw
        inc r12
    .endw
    mem_copy cells, next, W * H
    inc qword [gen]
endproc

proc population
    xor eax, eax
    xor ecx, ecx
    .while rcx < W * H
        movzx edx, byte [cells + rcx]
        add rax, rdx
        inc rcx
    .endw
endproc

; set(x, y) - make a cell alive
proc set, x, y
    mov rax, [y]
    imul rax, rax, W
    add rax, [x]
    mov byte [cells + rax], 1
endproc

; start_pattern() - a glider, a blinker and an R-pentomino
proc start_pattern
    mem_set cells, 0, W * H
    invoke set, 2, 1                ; glider
    invoke set, 3, 2
    invoke set, 1, 3
    invoke set, 2, 3
    invoke set, 3, 3
    invoke set, 30, 4               ; blinker
    invoke set, 31, 4
    invoke set, 32, 4
    invoke set, 20, 11              ; R-pentomino
    invoke set, 21, 11
    invoke set, 19, 12
    invoke set, 20, 12
    invoke set, 20, 13
    mov qword [gen], 0
endproc

proc randomize
    uses rbx
    xor ebx, ebx
    .while rbx < W * H
        rand_range 4
        .if rax == 0                ; a quarter of the cells alive
            mov byte [cells + rbx], 1
        .else
            mov byte [cells + rbx], 0
        .endif
        inc rbx
    .endw
    mov qword [gen], 0
endproc

; print_board(live, dead) - one text line per row
proc print_board, live, dead
    uses rbx, r12
    xor r12d, r12d
    .while r12 < H
        xor ebx, ebx
        .while rbx < W
            imul rax, r12, W
            add rax, rbx
            mov cl, [dead]
            .if byte [cells + rax] != 0
                mov cl, [live]
            .endif
            mov [line + rbx], cl
            inc rbx
        .endw
        mov byte [line + W], 10
        sys_write STDOUT, line, W + 1
        inc r12
    .endw
endproc

; key_waiting(ms) -> rax = 1 if a key arrives within ms milliseconds
proc key_waiting, ms
    local pfd
    mov dword [pfd], STDIN          ; struct pollfd { int fd; short events, revents }
    mov word [pfd + 4], POLLIN
    mov word [pfd + 6], 0
    lea rax, [pfd]
    sys_poll rax, 1, qword [ms]
    .if rax > 0
        return 1
    .endif
    return 0
endproc

proc watch
    uses rbx
    term_raw
    .if rax < 0
        fail "life: not a terminal (try --steps N)"
    .endif
    term_alt_screen
    term_hide_cursor
    term_clear
    xor ebx, ebx                    ; 1 = paused
    .while 1
        term_home
        term_fg GREEN
        invoke print_board, '#', ' '
        term_reset
        invoke population
        print "generation %d, %d alive   Space pause  n step  r random  q quit  ", qword [gen], rax
        term_clear_eol
        invoke key_waiting, 100     ; wait up to 100 ms for a key
        .if rax
            read_keycode
            .break rax == 'q' || rax == -1
            .if rax == ' '
                xor rbx, 1
            .elseif rax == 'n'
                invoke step
            .elseif rax == 'r'
                invoke randomize
            .endif
        .elseif rbx == 0
            invoke step
        .endif
    .endw
    term_cleanup
endproc

_start:
    args_init
    invoke start_pattern
    arg 1
    .if rax != 0
        str_eq rax, "--steps"
        .if rax == 0
            fail "usage: life [--steps N]"
        .endif
        arg 2
        .if rax == 0
            fail "usage: life [--steps N]"
        .endif
        parse_udec rax
        mov rbx, rax
        .while rbx > 0
            invoke step
            dec rbx
        .endw
        invoke population
        print "generation %d, %d alive\n", qword [gen], rax
        invoke print_board, '#', '.'
        sys_exit 0
    .endif
    rand_seed
    invoke watch
    sys_exit 0
```

```text
generation 8, 26 alive
........................................
........................................
........................................
....#...................................
.....#........................###.......
...###..................................
........................................
........................................
........................................
...................###..................
..................####..................
.................##..##.................
..................#.##..................
...................###..................
....................#...................
........................................
........................................
........................................
........................................
........................................
```

The pieces worth studying:

- **Two boards.** The next generation is computed into `next` while `cells` stays unchanged, then copied back. Writing into `cells` directly would let cells already updated affect their neighbours.
- **Edges.** `alive` reports every cell outside the board as dead, so the edges are dead space. Its single unsigned test `u>=` catches both sides at once: −1 read as unsigned is a huge number. (Exercise 3 joins them instead.)
- **The timing.** In the animation, `key_waiting` asks [[sys_poll]] "is a key there? wait at most 100 ms". That one call is both the frame delay and the keyboard check, so a key is handled at once instead of after a fixed sleep.
- **Overwrite, don't clear.** Each frame starts with [[term_home]] and draws over the old picture. Clearing the whole screen every frame makes it flicker.
- **Leaving cleanly.** [[term_alt_screen]] uses the terminal's second screen, so after `q` the user's scrollback is untouched; [[term_cleanup]] undoes raw mode, the alternate screen and the hidden cursor in one call.

The test output was checked cell for cell against a straightforward Python version of the same rules.

## Exercises

1. **Bar chart.** Read lines `LABEL VALUE` (values 0–100) and draw a horizontal bar for each, half a character per point: green below 40, yellow below 75, red from 75.
2. **Moving cursor.** Draw a 20 × 6 box with an `@` in it that the arrow keys (or `h j k l`) move, without leaving the box; `q` quits. In a terminal, redraw after every key. When the keys come from a pipe, just print the final picture and position.
3. **A board without edges.** Change Life so that the right edge joins the left and the bottom joins the top, then check that a glider, after 24 generations on a 10 × 8 board, has flown off one corner and come back at the other.

## Solutions

### 1. Bar chart

```nasm
; sol1_bars.asm - lesson 10, exercise 1: a coloured bar chart
; Each input line is "LABEL VALUE" (0..100); the bar is green below 40,
; yellow below 75, red from 75.

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size
line:   resb 128
cursor: resq 1
bar:    resb 64

section .text
global _start

_start:
    reader_init rd, STDIN
    mem_set bar, '#', 50
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 127
            mov rdx, 127
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        lea rax, [line]
        mov [cursor], rax
        next_token cursor, " "
        .continue rax == 0
        mov r12, rax                    ; label
        mov r13, rdx
        next_token cursor, " "
        .continue rax == 0
        parse_udec rax
        .if rax u> 100
            mov rax, 100
        .endif
        mov r14, rax                    ; value
        print "%-8S %3d ", r12, r13, r14
        .if r14 u< 40
            term_fg GREEN
        .elseif r14 u< 75
            term_fg YELLOW
        .else
            term_fg RED
        .endif
        mov rax, r14
        shr rax, 1                      ; 2 per character: at most 50
        sys_write STDOUT, bar, rax
        term_reset
        print_lit 10
    .endw
    sys_exit 0
```

Input:

```text
cpu 23
memory 61
disk 88
network 5
swap 100
```

```text
cpu       23 ^[[32m###########^[[0m
memory    61 ^[[33m##############################^[[0m
disk      88 ^[[31m############################################^[[0m
network    5 ^[[32m##^[[0m
swap     100 ^[[31m##################################################^[[0m
```

The bar is a slice of one buffer full of `#`: `sys_write` takes a length, so "print the first `value / 2` characters" costs no loop. `%-8S` left-aligns a pointer-and-length string, and [[term_reset]] after each bar keeps the colour from leaking into the next line.

### 2. Moving cursor

```nasm
; sol2_cursor.asm - lesson 10, exercise 2: move an @ with the arrow keys
; (or h j k l) inside a 20 x 6 box; q quits. In a terminal the box is
; redrawn after every key; with keys piped in, only the end result is shown.

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"
%include "str.inc"

%define BW 20
%define BH 6

section .bss
x:      resq 1
y:      resq 1
tty:    resq 1                          ; 1 = draw as we go
row:    resb BW + 3

section .text
global _start

proc draw
    uses rbx, r12
    .if qword [tty]
        term_home
    .endif
    mov byte [row], '+'
    mem_set row + 1, '-', BW
    mov byte [row + BW + 1], '+'
    mov byte [row + BW + 2], 10
    sys_write STDOUT, row, BW + 3
    xor r12d, r12d
    .while r12 < BH
        mov byte [row], '|'
        mem_set row + 1, ' ', BW
        mov byte [row + BW + 1], '|'
        .if r12 == [y]
            mov rax, [x]
            mov byte [row + 1 + rax], '@'
        .endif
        sys_write STDOUT, row, BW + 3
        inc r12
    .endw
    mov byte [row], '+'
    mem_set row + 1, '-', BW
    mov byte [row + BW + 1], '+'
    sys_write STDOUT, row, BW + 3
    print "x %d, y %d\n", qword [x], qword [y]
endproc

_start:
    term_raw
    .if rax == 0
        mov qword [tty], 1
        term_alt_screen
        term_hide_cursor
        term_clear
        invoke draw
    .endif
    .while 1
        read_keycode
        .break rax == 'q' || rax == -1
        ; (a condition joins with && or with ||, never both: so nest)
        .if rax == TK_LEFT || rax == 'h'
            .if qword [x] > 0
                dec qword [x]
            .endif
        .elseif rax == TK_RIGHT || rax == 'l'
            .if qword [x] < BW - 1
                inc qword [x]
            .endif
        .elseif rax == TK_UP || rax == 'k'
            .if qword [y] > 0
                dec qword [y]
            .endif
        .elseif rax == TK_DOWN || rax == 'j'
            .if qword [y] < BH - 1
                inc qword [y]
            .endif
        .endif
        .if qword [tty]
            invoke draw
        .endif
    .endw
    .if qword [tty]
        term_cleanup
    .else
        invoke draw
    .endif
    sys_exit 0
```

Keys (three right arrows, five `l`, two down arrows, eight `j`, one left arrow, `h`, `k`, `q`):

```text
^[[C^[[C^[[Clllll^[[B^[[Bjjjjjjjj^[[Dhkq
```

```text
+--------------------+
|                    |
|                    |
|                    |
|                    |
|      @             |
|                    |
+--------------------+
x 6, y 4
```

Eight `j` from row 2 would leave the box, so the `@` stops at the last row (5) and `k` takes it to 4; x goes 3 + 5 − 2 = 6. A condition can join tests with `&&` or with `||` but not both ([[if|.if]]), which is why "this key **and** there is room" became an `.if` inside an `.if`.

### 3. A board without edges

```nasm
; sol3_torus.asm - lesson 10, exercise 3: Life on a board without edges
; The right edge joins the left one and the bottom joins the top (a torus),
; so a glider flies on forever.   sol3_torus --steps N

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

%define W 10
%define H 8

section .bss
cells:  resb W * H
next:   resb W * H
line:   resb W + 1

section .text
global _start

; wrap(v, size) -> rax = v moved into 0 .. size-1 (v may be -1 or size)
proc wrap, v, size
    mov rax, [v]
    .if rax < 0
        add rax, [size]
    .elseif rax >= [size]
        sub rax, [size]
    .endif
endproc

proc neighbours, x, y
    uses rbx, r12, r13, r14
    xor ebx, ebx
    mov r12, -1
    .while r12 <= 1
        mov r13, -1
        .while r13 <= 1
            .if r12 != 0 || r13 != 0
                mov rax, [y]
                add rax, r12
                invoke wrap, rax, H
                imul r14, rax, W
                mov rax, [x]
                add rax, r13
                invoke wrap, rax, W
                add r14, rax
                movzx eax, byte [cells + r14]
                add rbx, rax
            .endif
            inc r13
        .endw
        inc r12
    .endw
    return rbx
endproc

proc step
    uses rbx, r12, r13
    xor r12d, r12d
    .while r12 < H
        xor ebx, ebx
        .while rbx < W
            invoke neighbours, rbx, r12
            imul r13, r12, W
            add r13, rbx
            mov cl, 0
            .if rax == 3
                mov cl, 1                       ; born or survives
            .elseif rax == 2 && byte [cells + r13] == 1
                mov cl, 1                       ; survives
            .endif
            mov [next + r13], cl
            inc rbx
        .endw
        inc r12
    .endw
    mem_copy cells, next, W * H
endproc

proc show
    uses rbx, r12
    xor r12d, r12d
    .while r12 < H
        xor ebx, ebx
        .while rbx < W
            imul rax, r12, W
            add rax, rbx
            mov cl, '.'
            .if byte [cells + rax] != 0
                mov cl, '#'
            .endif
            mov [line + rbx], cl
            inc rbx
        .endw
        mov byte [line + W], 10
        sys_write STDOUT, line, W + 1
        inc r12
    .endw
endproc

_start:
    args_init
    mov byte [cells + 0 * W + 1], 1     ; a glider in the top-left corner
    mov byte [cells + 1 * W + 2], 1
    mov byte [cells + 2 * W + 0], 1
    mov byte [cells + 2 * W + 1], 1
    mov byte [cells + 2 * W + 2], 1
    arg 2
    .if rax == 0
        fail "usage: sol3_torus --steps N"
    .endif
    parse_udec rax
    mov rbx, rax
    .while rbx > 0
        invoke step
        dec rbx
    .endw
    invoke show
    sys_exit 0
```

With `--steps 24`:

```text
......###.
..........
..........
..........
..........
..........
.......#..
........#.
```

A glider moves one cell diagonally every 4 generations, so after 24 it has moved 6 cells right and 6 down: from the top-left corner to the bottom-right, wrapped round. The whole change is `wrap`, which turns −1 into the last row or column and the size into 0. Neighbour counting needs no edge test any more.

## Going further

- [[term_ansi.inc]]: every macro, including the cursor and the screen size ([[term_size]]).
- [[Recipe - Interactive Terminal Program]].
- [[Application - todo]]: a full-screen list editor built the same way; [[ncurses.inc]] if you prefer the C library.

Next: [[Lesson 11 - Calling C and Floating Point]]
