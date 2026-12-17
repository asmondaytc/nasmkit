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
;                                  formats: %d %s %x ...; up to 8 args);
;                                  rax = 0, or ERR (-1): outside the window
;    curses_color N, FG, BG        define color pair N (-1 = terminal default);
;                                  eax = 0, or ERR (-1)
;    curses_key                    rax = next key (getch), ERR (-1) if none
;    curses_size                   rax = rows, rdx = columns
;  At the cursor (stdscr), in the current attributes:
;    curses_print FMT, args        formatted text (like mvprint); rax = 0,
;                                  or ERR (-1) if it ran out of the window
;    curses_addn TEXT, COLS        TEXT cut to COLS columns, UTF-8 aware
;                                  (CJK/emoji 2 columns, combining marks 0,
;                                  control characters and broken bytes '?');
;                                  a wide character that does not fit leaves
;                                  a space. rax = columns used (<= COLS)
;    curses_addn_dots TEXT, COLS   the same, ending in "…" when cut
;    curses_addn_tail TEXT, COLS   "…" and the END of TEXT when cut (paths)
;    curses_addspan PTR, LEN, SKIP, COLS
;                                  LEN bytes (-1 = up to the NUL), the first
;                                  SKIP columns left out (scrolling
;                                  sideways), at most COLS drawn; rax =
;                                  columns used, rdx = SKIP left over (for
;                                  a line drawn in pieces, one color each)
;    curses_pad N                  N spaces; rax = N (0 if N <= 0)
;    curses_fill                   spaces to the right edge (a selection bar,
;                                  a status line); rax = how many. Knows
;                                  when the text before already reached the
;                                  edge (curses wrapped the cursor then)
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 and the xmm registers (C
;  calls); curses_size only rax and rdx.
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
extern nk_curses_addspan, nk_curses_addn, nk_curses_addn_dots
extern nk_curses_addn_tail, nk_curses_pad, nk_curses_fill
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

%macro curses_print 1-9.nolist          ; FMT, args...
  %if %0 > 1
    __nk_push_args_rev %{2:-1}
  %endif
  __nk_fmt_to_r11 %1
  mov rdi, -1                             ; no row: at the cursor
  xor esi, esi
  mov rdx, r11                            ; fmt
  mov rcx, rsp                            ; args
  mov r8d, %0 - 1                         ; nargs
  call nk_curses_vprint
  %if %0 > 1
    add rsp, 8 * (%0 - 1)
  %endif
%endmacro

%macro curses_addn 2.nolist             ; TEXT, COLS
  __nk_load_c %1, %2
  call nk_curses_addn
%endmacro

%macro curses_addn_dots 2.nolist        ; TEXT, COLS
  __nk_load_c %1, %2
  call nk_curses_addn_dots
%endmacro

%macro curses_addn_tail 2.nolist        ; TEXT, COLS
  __nk_load_c %1, %2
  call nk_curses_addn_tail
%endmacro

%macro curses_addspan 4.nolist          ; PTR, LEN, SKIP, COLS
  __nk_load_c %1, %2, %3, %4
  call nk_curses_addspan
%endmacro

%macro curses_pad 1.nolist              ; N
  __nk_load_c %1
  call nk_curses_pad
%endmacro

%macro curses_fill 0.nolist
  call nk_curses_fill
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
