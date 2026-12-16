; =============================================================================
;  io.inc - printing numbers/strings, parsing, error handling       (nasmkit)
; =============================================================================
;  Runtime routines live in libnasmkit.a (linked automatically by nkbuild).
;  All macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 (caller-saved set).
;
;  Output:
;    print_udec  V          unsigned decimal   (eprint_udec -> stderr)
;    print_sdec  V          signed decimal     (eprint_sdec -> stderr)
;    print_hex   V [, W]    0x... hex, at least W digits (default 1)
;    print_cstr  PTR        NUL-terminated string (eprint_cstr -> stderr)
;    print_nl               newline
;  Strings / numbers:
;    strlen      PTR        rax = length
;    parse_udec  PTR        rax = value, rdx = first non-digit char
;  Errors (syscalls return -errno in rax):
;    jerr  LABEL            jump if rax holds an error (-4095..-1)
;    or_die "message"       if rax is an error: print "message: <strerror>
;                           (errno N)" to stderr and exit 1
;    die   "message"        same, unconditionally (rax must hold -errno)
;    fail  "message"        print "message" to stderr and exit 1
;    quit  STATUS           end the program, running cleanup first: if
;                           term_raw is active the terminal is restored
;  die, or_die and fail also run that cleanup (sys_exit does not).
;    eprint_errno           print strerror text for rax = -errno to stderr
;    errno_str ERR          rax = that text as a NUL-terminated string (read
;                           only), for ERR = -errno or errno: "No such file
;                           or directory"; "Unknown error" for others
;  Terminals:
;    is_tty FD              rax = 1 if FD is a terminal, else 0 (a file, a
;                           pipe, /dev/null, a closed FD), like isatty(3)
; =============================================================================

%ifndef NASMKIT_IO_INC
%define NASMKIT_IO_INC

%include "syscalls.inc"
%include "proc.inc"             ; proc, .if, .while ... are always available

extern nk_strlen, nk_fput_udec, nk_fput_sdec, nk_fput_hex, nk_fput_cstr
extern nk_parse_udec, nk_errno_str, nk_die_errno, nk_exit, nk_exit_hook
extern nk_leave_screen, nk_is_tty

%macro print_udec 1.nolist
  __nk_load_c STDOUT, %1
  call nk_fput_udec
%endmacro
%macro eprint_udec 1.nolist
  __nk_load_c STDERR, %1
  call nk_fput_udec
%endmacro
%macro print_sdec 1.nolist
  __nk_load_c STDOUT, %1
  call nk_fput_sdec
%endmacro
%macro eprint_sdec 1.nolist
  __nk_load_c STDERR, %1
  call nk_fput_sdec
%endmacro
%macro print_hex 1-2.nolist 1
  __nk_load_c STDOUT, %1, %2
  call nk_fput_hex
%endmacro
%macro print_cstr 1.nolist
  __nk_load_c STDOUT, %1
  call nk_fput_cstr
%endmacro
%macro eprint_cstr 1.nolist
  __nk_load_c STDERR, %1
  call nk_fput_cstr
%endmacro
%macro print_nl 0.nolist
  print_lit 10
%endmacro

%macro strlen 1.nolist
  __nk_load_c %1
  call nk_strlen
%endmacro
%macro parse_udec 1.nolist
  __nk_load_c %1
  call nk_parse_udec
%endmacro

%macro jerr 1.nolist
  cmp rax, -4095
  jae %1
%endmacro
%macro die 1+.nolist
  neg rax
  push rax
  call nk_leave_screen                    ; a full-screen program's terminal
  eprint_lit %1, ": "
  pop rdi
  call nk_die_errno
%endmacro
%macro or_die 1+.nolist
  cmp rax, -4095
  jb %%ok
  die %1
%%ok:
%endmacro
%macro eprint_errno 0.nolist
  mov rdi, rax
  neg rdi
  call nk_errno_str
  eprint_cstr rax
%endmacro
%macro errno_str 1.nolist
  __nk_load_c %1
  mov rax, rdi
  neg rdi                                 ; -errno -> errno; errno stays
  cmovs rdi, rax
  call nk_errno_str
%endmacro
%macro is_tty 1.nolist
  __nk_load_c %1
  call nk_is_tty
%endmacro
%macro fail 1+.nolist
  call nk_leave_screen                    ; so the message stays visible
  eprint_lit %1, 10
  mov edi, 1
  call nk_exit
%endmacro
%macro quit 1.nolist
  __nk_load_c %1
  call nk_exit
%endmacro

%endif ; NASMKIT_IO_INC
