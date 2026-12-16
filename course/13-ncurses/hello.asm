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
