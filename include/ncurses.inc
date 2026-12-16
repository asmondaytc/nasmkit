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
;
;  nasmkit helpers (lib/curses.asm):
;    curses_start                  setlocale, initscr, cbreak, noecho, keypad,
;                                  colors; rax = stdscr. The terminal is given
;                                  back by die/quit/fail and crash reports too
;    curses_end                    endwin
;    mvprint ROW, COL, FMT, args   print formatted text at a position (nasmkit
;                                  formats: %d %s %x ...; up to 8 args)
;    curses_color N, FG, BG        define color pair N (-1 = terminal default)
;    curses_key                    rax = next key (getch), ERR (-1) if none
;    curses_size                   rax = rows, rdx = columns
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 (C calls).
; =============================================================================

%ifndef NASMKIT_NCURSES_INC
%define NASMKIT_NCURSES_INC

%include "ccall.inc"
%include "fmt.inc"              ; mvprint uses nasmkit's formatter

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

%ifndef NASMKIT_BUILDING_LIB
extern nk_curses_start, nk_curses_end, nk_curses_cleanup
extern nk_curses_vprint, nk_curses_key
%endif

%macro curses_start 0.nolist
  call nk_curses_start
%endmacro

%macro curses_end 0.nolist
  call nk_curses_end
%endmacro

%macro mvprint 3-11.nolist              ; ROW, COL, FMT, args...
  %if %0 > 3
    __nk_push_args_rev %{4:-1}
  %endif
  __nk_check_arg %1
  __nk_check_arg %2
  push %1                                 ; row
  push %2                                 ; col
  __nk_fmt_to_r11 %3
  pop rsi                                 ; col
  pop rdi                                 ; row
  mov rdx, r11                            ; fmt
  mov rcx, rsp                            ; args
  mov r8d, %0 - 3                         ; nargs
  call nk_curses_vprint
  %if %0 > 3
    add rsp, 8 * (%0 - 3)
  %endif
%endmacro

%macro curses_color 3.nolist            ; N, FG, BG
  ccall init_pair, %1, %2, %3
%endmacro

%macro curses_key 0.nolist
  call nk_curses_key
%endmacro

%macro curses_size 0.nolist
  movsxd rax, dword [LINES]
  movsxd rdx, dword [COLS]
%endmacro

; colors
%define COLOR_DEFAULT -1                ; the terminal's own (use_default_colors)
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
