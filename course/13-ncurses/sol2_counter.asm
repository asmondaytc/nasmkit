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
