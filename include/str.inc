; =============================================================================
;  str.inc - strings, memory blocks and number parsing              (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, no libc. Strings are NUL-terminated. Macros
;  clobber rax, rcx, rdx, rsi, rdi, r8-r11 (like other library calls).
;  strlen and parse_udec are in io.inc; formatting numbers is sprint (fmt.inc).
;
;  Comparing
;    str_eq   A, B            rax = 1 if equal, else 0
;    str_cmp  A, B            rax < 0, 0, > 0 (byte order, like strcmp)
;    str_starts S, PREFIX     rax = 1 / 0
;    str_ends   S, SUFFIX     rax = 1 / 0
;  Copying (never write more than SIZE bytes; always NUL-terminate)
;    str_copy DST, SRC, SIZE  rax = strlen(SRC); rax >= SIZE: it was cut
;    str_cat  DST, SRC, SIZE  rax = length of the whole result; >= SIZE: cut
;  Searching
;    str_chr  S, CHAR         rax = pointer to first CHAR, or 0
;    str_find S, NEEDLE       rax = pointer to first NEEDLE, or 0
;  Changing / splitting (S itself is changed only by upper/lower)
;    str_upper S   str_lower S      ASCII case, in place; rax = S
;    str_trim S                     rax = first non-blank, rdx = length
;    next_token CURSOR, DELIMS      rax = next token (0 at end), rdx = length;
;                                   CURSOR = address of a qword pointing into
;                                   the string; it moves past the token
;  Numbers
;    parse_sdec PTR           rax = signed value, rdx = first byte not used
;    parse_hex  PTR           rax = value (optional 0x), rdx = first unused
;  UTF-8 text on a terminal
;    utf8_decode PTR          rax = code point at PTR, rdx = its bytes (1-4);
;                             invalid bytes: U+FFFD and 1 byte; NUL: 0
;    char_width CP            rax = columns: 0, 1 or 2 (CJK, emoji: 2)
;    str_width S              rax = columns of a NUL-terminated string
;  Memory blocks
;    mem_copy DST, SRC, N     rax = DST (overlap-safe, like memmove)
;    mem_set  DST, BYTE, N    rax = DST
;    mem_eq   A, B, N         rax = 1 if equal
;
;  Searching memory (SIMD: AVX2 when the CPU has it, else SSE2; buffers of
;  any length and alignment, never read past their end)
;    mem_find BUF, LEN, NEEDLE, NLEN    rax = address of the first copy of
;                             the NLEN bytes at NEEDLE in BUF, or 0
;                             (NLEN = 0: BUF)
;    mem_find_nocase BUF, LEN, NEEDLE, NLEN   the same, ASCII letters in
;                             either case ("ab" finds "aB")
;    mem_chr  BUF, LEN, BYTE  rax = address of the first BYTE, or 0
;    mem_rchr BUF, LEN, BYTE  rax = address of the last BYTE, or 0
;    mem_count BUF, LEN, BYTE rax = how many times BYTE is in BUF (count
;                             lines with 10)
;    These five also clobber vector registers (ymm on AVX2 CPUs): mem_find,
;    mem_find_nocase and mem_count xmm0-xmm7, mem_chr and mem_rchr xmm0-xmm1.
; =============================================================================

%ifndef NASMKIT_STR_INC
%define NASMKIT_STR_INC

%include "syscalls.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...
%include "proc.inc"              ; proc, .if, .while ... come along

%ifndef NASMKIT_BUILDING_LIB
extern nk_str_eq, nk_str_cmp, nk_str_copy, nk_str_cat, nk_str_find
extern nk_str_chr, nk_str_starts, nk_str_ends, nk_str_upper, nk_str_lower
extern nk_str_trim, nk_next_token, nk_mem_copy, nk_mem_set, nk_mem_eq
extern nk_parse_sdec, nk_parse_hex
extern nk_mem_find, nk_mem_find_nocase, nk_mem_chr, nk_mem_rchr, nk_mem_count
extern nk_utf8_decode, nk_char_width, nk_str_width
%endif

%macro __nk_str_call 2-4.nolist          ; ROUTINE, args...
  __nk_load_c %{2:-1}
  call %1
%endmacro

%macro str_eq 2.nolist
  __nk_str_call nk_str_eq, %1, %2
%endmacro
%macro str_cmp 2.nolist
  __nk_str_call nk_str_cmp, %1, %2
%endmacro
%macro str_starts 2.nolist
  __nk_str_call nk_str_starts, %1, %2
%endmacro
%macro str_ends 2.nolist
  __nk_str_call nk_str_ends, %1, %2
%endmacro
%macro str_copy 3.nolist
  __nk_str_call nk_str_copy, %1, %2, %3
%endmacro
%macro str_cat 3.nolist
  __nk_str_call nk_str_cat, %1, %2, %3
%endmacro
%macro str_chr 2.nolist
  __nk_str_call nk_str_chr, %1, %2
%endmacro
%macro str_find 2.nolist
  __nk_str_call nk_str_find, %1, %2
%endmacro
%macro str_upper 1.nolist
  __nk_load_c %1
  call nk_str_upper
%endmacro
%macro str_lower 1.nolist
  __nk_load_c %1
  call nk_str_lower
%endmacro
%macro str_trim 1.nolist
  __nk_load_c %1
  call nk_str_trim
%endmacro
%macro next_token 2.nolist
  __nk_str_call nk_next_token, %1, %2
%endmacro
%macro parse_sdec 1.nolist
  __nk_load_c %1
  call nk_parse_sdec
%endmacro
%macro parse_hex 1.nolist
  __nk_load_c %1
  call nk_parse_hex
%endmacro
%macro utf8_decode 1.nolist
  __nk_str_call nk_utf8_decode, %1
%endmacro
%macro char_width 1.nolist
  __nk_str_call nk_char_width, %1
%endmacro
%macro str_width 1.nolist
  __nk_str_call nk_str_width, %1
%endmacro
%macro mem_copy 3.nolist
  __nk_str_call nk_mem_copy, %1, %2, %3
%endmacro
%macro mem_set 3.nolist
  __nk_str_call nk_mem_set, %1, %2, %3
%endmacro
%macro mem_eq 3.nolist
  __nk_str_call nk_mem_eq, %1, %2, %3
%endmacro

%macro mem_find 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_mem_find
%endmacro
%macro mem_find_nocase 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_mem_find_nocase
%endmacro
%macro mem_chr 3.nolist
  __nk_str_call nk_mem_chr, %1, %2, %3
%endmacro
%macro mem_rchr 3.nolist
  __nk_str_call nk_mem_rchr, %1, %2, %3
%endmacro
%macro mem_count 3.nolist
  __nk_str_call nk_mem_count, %1, %2, %3
%endmacro

%endif ; NASMKIT_STR_INC
