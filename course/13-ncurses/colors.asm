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
