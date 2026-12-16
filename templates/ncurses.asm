; {{NAME}}.asm - ncurses program

%include "ncurses.inc"

section .rodata
cstr title, "{{NAME}} - press q to quit"

section .text
global main

cfunc main
    ccall initscr
    ccall cbreak
    ccall noecho
    ccall keypad, qword [stdscr], TRUE
    ccall curs_set, 0

    ccall mvaddstr, 0, 0, title
.loop:
    ccall refresh
    ccall getch
    cmp eax, 'q'
    je .done
    ; handle key in eax here (KEY_UP, KEY_DOWN, ...)
    jmp .loop

.done:
    ccall endwin
    xor eax, eax
cret
