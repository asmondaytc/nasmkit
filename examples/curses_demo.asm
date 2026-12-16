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
