; =============================================================================
;  term_ansi.inc - terminal control with ANSI escapes, no libraries (nasmkit)
; =============================================================================
;
;  Built on syscalls.inc plus a few small routines in libnasmkit.a (linked
;  automatically by nkbuild). Works in _start programs and in main programs.
;
;  Literal macros (constant output):
;    term_clear  term_home  term_clear_line  term_clear_eol
;    term_hide_cursor  term_show_cursor  term_reset
;    term_bold  term_dim  term_underline  term_reverse
;    term_alt_screen  term_main_screen
;    term_fg COLOR        term_bg COLOR          (COLOR = constant, 0..7)
;    term_fg_bright COLOR term_bg_bright COLOR
;
;  Runtime macros (any operand; clobber rax rcx rdx rsi rdi r8-r11):
;    term_goto ROW, COL   1-based, like the terminal
;    term_sgr  N          emit ESC[Nm  (any SGR code)
;    term_raw             no echo, no line buffering (key at a time)
;    term_restore         restore the mode saved by term_raw
;    term_cleanup         restore everything: mode, colors, cursor, screen
;                         (automatic on die/fail/quit and on Ctrl+C etc.
;                         once term_raw has been called)
;    read_key             rax = next byte from stdin, or -1 on EOF/error
;
;  Also includes io.inc (print_udec, print_hex, print_cstr, or_die, ...).
; =============================================================================

%ifndef NASMKIT_TERM_ANSI_INC
%define NASMKIT_TERM_ANSI_INC

%include "syscalls.inc"
%include "io.inc"

%define ESC 27

%define BLACK    0
%define RED      1
%define GREEN    2
%define YELLOW   3
%define BLUE     4
%define MAGENTA  5
%define CYAN     6
%define WHITE    7
%define DEFAULT  9

extern nk_term_goto, nk_term_sgr, nk_term_raw, nk_term_restore
extern nk_read_key, nk_term_cleanup, nk_term_cursor_hidden, nk_term_alt

; ------------------------------------------------------------- literals ---
%macro term_clear 0.nolist
  print_lit ESC, "[2J", ESC, "[H"
%endmacro
%macro term_home 0.nolist
  print_lit ESC, "[H"
%endmacro
%macro term_clear_line 0.nolist
  print_lit ESC, "[2K", 13
%endmacro
%macro term_clear_eol 0.nolist
  print_lit ESC, "[K"
%endmacro
%macro term_hide_cursor 0.nolist
  print_lit ESC, "[?25l"
  mov byte [nk_term_cursor_hidden], 1     ; so cleanup shows it again
%endmacro
%macro term_show_cursor 0.nolist
  print_lit ESC, "[?25h"
  mov byte [nk_term_cursor_hidden], 0
%endmacro
%macro term_reset 0.nolist
  print_lit ESC, "[0m"
%endmacro
%macro term_bold 0.nolist
  print_lit ESC, "[1m"
%endmacro
%macro term_dim 0.nolist
  print_lit ESC, "[2m"
%endmacro
%macro term_underline 0.nolist
  print_lit ESC, "[4m"
%endmacro
%macro term_reverse 0.nolist
  print_lit ESC, "[7m"
%endmacro
%macro term_alt_screen 0.nolist
  print_lit ESC, "[?1049h"
  mov byte [nk_term_alt], 1               ; so cleanup leaves it again
%endmacro
%macro term_main_screen 0.nolist
  print_lit ESC, "[?1049l"
  mov byte [nk_term_alt], 0
%endmacro

; ESC[<n>m with n computed at assembly time
%macro __nk_sgr_const 1.nolist
  %assign %%n %1
  %defstr %%s %%n
  print_lit ESC, "[", %%s, "m"
%endmacro
%macro term_fg 1.nolist
  __nk_sgr_const 30 + (%1)
%endmacro
%macro term_bg 1.nolist
  __nk_sgr_const 40 + (%1)
%endmacro
%macro term_fg_bright 1.nolist
  __nk_sgr_const 90 + (%1)
%endmacro
%macro term_bg_bright 1.nolist
  __nk_sgr_const 100 + (%1)
%endmacro

; -------------------------------------------------------------- runtime ---
%macro term_goto 2.nolist
  __nk_load_c %1, %2
  call nk_term_goto
%endmacro
%macro term_sgr 1.nolist
  __nk_load_c %1
  call nk_term_sgr
%endmacro
%macro term_raw 0.nolist
  call nk_term_raw
%endmacro
%macro term_restore 0.nolist
  call nk_term_restore
%endmacro
; term_cleanup: restore termios, reset attributes, show the cursor and leave
; the alternate screen if they were changed. die/fail/quit and the signals
; SIGINT/SIGTERM/SIGHUP/SIGQUIT do this automatically once term_raw is used.
%macro term_cleanup 0.nolist
  call nk_term_cleanup
%endmacro
%macro read_key 0.nolist
  call nk_read_key
%endmacro
%endif ; NASMKIT_TERM_ANSI_INC
