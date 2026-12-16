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
