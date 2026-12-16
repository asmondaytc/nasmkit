; =============================================================================
;  ncurses.inc - ncurses from NASM                                  (nasmkit)
; =============================================================================
;  Program must define "global main". nkbuild links -lncursesw when it sees
;  this include. All calls go through ccall (see ccall.inc).
;
;    ccall initscr
;    ccall mvaddstr, 2, 4, hello       ; row, col, NUL-terminated string
;    ccall getch                       ; eax = key (KEY_UP etc. need keypad)
;    ccall endwin
;
;  stdscr is a pointer variable inside the library:  mov rdi, [stdscr]
;  or pass it straight to ccall:                      ccall keypad, qword [stdscr], 1
; =============================================================================

%ifndef NASMKIT_NCURSES_INC
%define NASMKIT_NCURSES_INC

%include "ccall.inc"

extern stdscr, curscr, LINES, COLS
extern initscr, endwin, isendwin, refresh, wrefresh, doupdate
extern clear, erase, clrtoeol, clrtobot
extern cbreak, nocbreak, raw, noraw, echo, noecho, nodelay, halfdelay
extern keypad, curs_set, timeout, napms, beep, flash
extern getch, wgetch, ungetch
extern move, wmove, addch, waddch, mvaddch, addstr, waddstr, mvaddstr
extern addnstr, mvaddnstr, printw, mvprintw, wprintw, mvwprintw
extern attron, attroff, attrset, wattron, wattroff
extern has_colors, start_color, use_default_colors, init_pair, init_color
extern getmaxx, getmaxy, getcurx, getcury
extern newwin, delwin, box, wborder, wclear, werase
extern mousemask, getmouse

; colors
%define COLOR_BLACK   0
%define COLOR_RED     1
%define COLOR_GREEN   2
%define COLOR_YELLOW  3
%define COLOR_BLUE    4
%define COLOR_MAGENTA 5
%define COLOR_CYAN    6
%define COLOR_WHITE   7

; attributes (chtype bits)
%define A_NORMAL      0
%define A_STANDOUT    (1 << 16)
%define A_UNDERLINE   (1 << 17)
%define A_REVERSE     (1 << 18)
%define A_BLINK       (1 << 19)
%define A_DIM         (1 << 20)
%define A_BOLD        (1 << 21)
%define COLOR_PAIR(n) ((n) << 8)

; keys returned by getch with keypad enabled
%define ERR           -1
%define KEY_DOWN      0402o
%define KEY_UP        0403o
%define KEY_LEFT      0404o
%define KEY_RIGHT     0405o
%define KEY_HOME      0406o
%define KEY_BACKSPACE 0407o
%define KEY_F(n)      (0410o + (n))
%define KEY_DC        0512o
%define KEY_NPAGE     0522o
%define KEY_PPAGE     0523o
%define KEY_ENTER     0527o
%define KEY_END       0550o
%define KEY_RESIZE    0632o

%endif ; NASMKIT_NCURSES_INC
