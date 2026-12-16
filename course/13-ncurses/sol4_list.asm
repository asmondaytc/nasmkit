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
