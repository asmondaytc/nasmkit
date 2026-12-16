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
