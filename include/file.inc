; =============================================================================
;  file.inc - whole files and lines                                 (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a. Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
;
;  Whole files:
;    read_file  PATH            rax = data (NUL-terminated, writable) or -errno
;                               rdx = size in bytes
;    free_file  DATA            release what read_file returned
;    write_file PATH, BUF, LEN  create/truncate (0644) and write; rax = 0/-errno
;
;  Lines of a buffer in memory (e.g. from read_file):
;    next_line  CURSOR          CURSOR = address of a qword holding the current
;                               position; rax = line start (0 at end),
;                               rdx = length without the newline,
;                               rcx = 1 if a newline ended it (0 = last line
;                               with no newline)
;
;  Lines from a file descriptor (stdin, pipes, big files), buffered:
;    section .bss
;    rd: resb NkReader_size
;    ...
;    reader_init rd, STDIN
;    read_line   rd             rax = line, rdx = length (no newline),
;                               rcx = 1 if a newline ended it;
;                               rax = 0 at end of input, -errno on error.
;                               The line is valid until the next read_line.
; =============================================================================

%ifndef NASMKIT_FILE_INC
%define NASMKIT_FILE_INC

%include "syscalls.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...
%include "proc.inc"              ; proc, .if, .while ... come along

%define NK_READER_BUFSZ 65536

struc NkReader
  .fd:  resq 1
  .pos: resq 1          ; next unread byte in buf
  .len: resq 1          ; valid bytes in buf
  .eof: resq 1
  .buf: resb NK_READER_BUFSZ
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_read_file, nk_free_file, nk_write_file, nk_next_line
extern nk_reader_init, nk_read_line
%endif

%macro read_file 1.nolist
  __nk_load_c %1
  call nk_read_file
%endmacro
%macro free_file 1.nolist
  __nk_load_c %1
  call nk_free_file
%endmacro
%macro write_file 3.nolist
  __nk_load_c %1, %2, %3
  call nk_write_file
%endmacro
%macro next_line 1.nolist
  __nk_load_c %1
  call nk_next_line
%endmacro
%macro reader_init 2.nolist
  __nk_load_c %1, %2
  call nk_reader_init
%endmacro
%macro read_line 1.nolist
  __nk_load_c %1
  call nk_read_line
%endmacro

%endif ; NASMKIT_FILE_INC
