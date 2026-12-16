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
