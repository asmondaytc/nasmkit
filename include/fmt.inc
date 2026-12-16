; =============================================================================
;  fmt.inc - formatted output: print, eprint, fprint, sprint         (nasmkit)
; =============================================================================
;
;    print  FMT [, arg ...]               to stdout
;    eprint FMT [, arg ...]               to stderr
;    fprint FD, FMT [, arg ...]           to any file descriptor
;    sprint BUF, SIZE, FMT [, arg ...]    into memory, NUL-terminated
;
;    print "%s has %d items (0x%x)\n", rsi, rax, rbx
;
;  FMT is a string literal or the label of a NUL-terminated string.
;  Up to 10 arguments, each one 64-bit value (register, immediate, label,
;  qword [mem]); %S takes two (pointer, length).
;
;  Conversions:
;    %d %i  signed decimal      %u  unsigned decimal
;    %x %X  hex                 %o  octal          %b  binary
;    %p     0x-prefixed hex     %c  character      %%  a percent sign
;    %s     NUL-terminated string (NULL prints "(null)")
;    %S     string given as pointer, length (two arguments)
;    %f     double, fixed point (default 6 decimals)
;    %e     double, scientific (1.500000e+03)
;  Doubles are passed as their 64-bit pattern: a qword [mem] holding the
;  double, or a register after  movq rax, xmm0.
;  Flags/width/precision as in C:  %-10s  %08x  %+d  %5.2f  %.3s
;  Escapes inside FMT: \n \t \r \e \\ \0  (backquote strings work too)
;
;  Sizes for people:
;    fmt_size BUF, BYTES      BUF (at least FMT_SIZE_MAX = 16 bytes) = the
;                             size as text, NUL-terminated; rax = length:
;                             "1023 B", "1.0 KiB", "4.5 KiB", "293.0 KiB",
;                             "1.2 MiB" ... "16.0 EiB" (one decimal from
;                             1024 bytes, rounded to the nearest; a size that
;                             rounds to 1024.0 of a unit is 1.0 of the next)
;
;  Result: print/eprint/fprint: rax = bytes written or -errno (one write()
;  per 512 bytes of output, so output is never held back or reordered).
;  sprint: rax = length of the full text; rax >= SIZE means it was cut.
;  Clobbers rax, rcx, rdx, rsi, rdi, r8-r11 (like other library calls).
;  Includes io.inc, so quit, or_die, fail, print_lit ... are available too.
; =============================================================================

%ifndef NASMKIT_FMT_INC
%define NASMKIT_FMT_INC

%include "syscalls.inc"
%include "io.inc"               ; print_* helpers, quit, or_die, fail ...
%include "proc.inc"              ; proc, .if, .while ... come along

extern nk_vfprint, nk_vsprint, nk_fmt_size

%define FMT_SIZE_MAX 16          ; room fmt_size needs (it writes at most 11)

; push the format arguments last-to-first so arg 1 ends up at [rsp]
%macro __nk_push_args_rev 0-10.nolist
  %rep %0
    %rotate -1
    __nk_push_arg %1
  %endrep
%endmacro

; __nk_fmt_to_r11 FMT - format address into r11 (r11 is never an argument)
%macro __nk_fmt_to_r11 1.nolist
  %ifstr %1
    [section .rodata]
    %%s: db %1, 0
    __SECT__
    lea r11, [%%s]
  %else
    __nk_check_arg %1
    %ifnidni %1, r11
      mov r11, %1
    %endif
  %endif
%endmacro

; Every user value is pushed or copied before any register it might live in
; is overwritten, so any register can hold any argument.
%macro fprint 2-12.nolist                ; FD, FMT, args...
  %if %0 > 2
    __nk_push_args_rev %{3:-1}
  %endif
  __nk_check_arg %1
  push %1                                 ; fd
  __nk_fmt_to_r11 %2
  pop rdi                                 ; fd
  mov rsi, r11                            ; fmt
  mov rdx, rsp                            ; args
  mov ecx, %0 - 2                         ; nargs
  call nk_vfprint
  %if %0 > 2
    add rsp, 8 * (%0 - 2)
  %endif
%endmacro

%macro print 1-11.nolist
  fprint STDOUT, %{1:-1}
%endmacro

%macro eprint 1-11.nolist
  fprint STDERR, %{1:-1}
%endmacro

%macro sprint 3-13.nolist                ; BUF, SIZE, FMT, args...
  %if %0 > 3
    __nk_push_args_rev %{4:-1}
  %endif
  __nk_check_arg %1
  __nk_check_arg %2
  push %1                                 ; buf
  push %2                                 ; size
  __nk_fmt_to_r11 %3
  pop rsi                                 ; size
  pop rdi                                 ; buf
  mov rdx, r11                            ; fmt
  mov rcx, rsp                            ; args
  mov r8d, %0 - 3                         ; nargs
  call nk_vsprint
  %if %0 > 3
    add rsp, 8 * (%0 - 3)
  %endif
%endmacro

; fmt_size BUF, BYTES  ->  rax = length of the text written to BUF
%macro fmt_size 2.nolist
  __nk_load_c %1, %2
  call nk_fmt_size
%endmacro

%endif ; NASMKIT_FMT_INC
