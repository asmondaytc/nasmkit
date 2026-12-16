; =============================================================================
;  buf.inc - a growable byte buffer: build text, then write it      (nasmkit)
; =============================================================================
;  An NkBuf is a 24-byte struct you put anywhere (.bss, a local, a heap
;  block). All zeros is a valid empty buffer, so buf_init is optional for
;  one in .bss:
;      section .bss
;      out: resb NkBuf_size
;      ...
;      buf_str   out, "total: "
;      buf_udec  out, rbx
;      buf_print out, " (%d%%)\n", r12
;      buf_write out, STDOUT              ; rax = 0 or -errno
;
;    buf_init B [, CAP]       empty buffer; CAP > 0 reserves that much now
;    buf_free B               release the memory; B is empty (and usable) again
;    buf_clear B              len = 0, memory kept (for reuse in a loop)
;  Appending (each one grows the buffer as needed):
;    buf_add  B, PTR, LEN     LEN bytes from PTR
;    buf_str  B, CSTR         a NUL-terminated string (or a "literal")
;    buf_byte B, BYTE         one byte (the low 8 bits of BYTE)
;    buf_udec B, N            unsigned decimal
;    buf_sdec B, N            signed decimal
;    buf_hex  B, N [, W]      0x... hex, at least W digits (default 1),
;                             like print_hex
;    buf_size B, BYTES        a size for people, like fmt_size (fmt.inc):
;                             "1023 B", "4.5 KiB", "1.2 MiB" ...
;    buf_print B, FMT [, arg ...]   formatted, exactly like print (fmt.inc):
;                             rax = bytes appended
;  Using the contents:
;    buf_write B, FD          write everything to FD (retries short writes
;                             and EINTR); rax = 0 or -errno. B is unchanged.
;    buf_flush B, FD          buf_write, then buf_clear (also on an error)
;    buf_cstr B               put a NUL after the text (not counted in len);
;                             rax = data, a C string until the next append
;  Writing into the buffer directly:
;    buf_reserve B, N         make room for N more bytes; rax = where they go
;                             (data + len)
;    buf_commit B, N          count N bytes written there (len += N);
;                             more than was reserved stops the program
;
;  Fields: [B + NkBuf.data] (the bytes), [B + NkBuf.len] (how many),
;  [B + NkBuf.cap] (room before the next growth). The text is NOT
;  NUL-terminated (use buf_cstr when you need that).
;  GROWING MOVES THE DATA: any append, buf_reserve or buf_cstr may move it,
;  so re-read [B + NkBuf.data] after them; never keep the old pointer.
;  Memory comes from heap.inc (capacity doubles, at least 64 bytes); out of
;  memory stops the program with "nasmkit: out of memory (buf)", exit 1.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11.
; =============================================================================

%ifndef NASMKIT_BUF_INC
%define NASMKIT_BUF_INC

%include "syscalls.inc"
%ifndef NASMKIT_BUILDING_LIB
%include "fmt.inc"               ; buf_print shares print's formatter
%endif

struc NkBuf
  .data: resq 1
  .len:  resq 1
  .cap:  resq 1
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_buf_init, nk_buf_free, nk_buf_clear, nk_buf_add, nk_buf_str
extern nk_buf_byte, nk_buf_udec, nk_buf_sdec, nk_buf_hex, nk_buf_write
extern nk_buf_flush, nk_buf_cstr, nk_buf_reserve, nk_buf_commit, nk_vbprint
extern nk_buf_size
%endif


%macro buf_init 1-2.nolist 0
  __nk_load_c %1, %2
  call nk_buf_init
%endmacro
%macro buf_free 1.nolist
  __nk_load_c %1
  call nk_buf_free
%endmacro
%macro buf_clear 1.nolist
  __nk_load_c %1
  call nk_buf_clear
%endmacro
%macro buf_add 3.nolist
  __nk_load_c %1, %2, %3
  call nk_buf_add
%endmacro
%macro buf_str 2.nolist
  __nk_load_c %1, %2
  call nk_buf_str
%endmacro
%macro buf_byte 2.nolist
  __nk_load_c %1, %2
  call nk_buf_byte
%endmacro
%macro buf_udec 2.nolist
  __nk_load_c %1, %2
  call nk_buf_udec
%endmacro
%macro buf_sdec 2.nolist
  __nk_load_c %1, %2
  call nk_buf_sdec
%endmacro
%macro buf_hex 2-3.nolist 1
  __nk_load_c %1, %2, %3
  call nk_buf_hex
%endmacro
%macro buf_size 2.nolist
  __nk_load_c %1, %2
  call nk_buf_size
%endmacro
%macro buf_write 2.nolist
  __nk_load_c %1, %2
  call nk_buf_write
%endmacro
%macro buf_flush 2.nolist
  __nk_load_c %1, %2
  call nk_buf_flush
%endmacro
%macro buf_cstr 1.nolist
  __nk_load_c %1
  call nk_buf_cstr
%endmacro
%macro buf_reserve 2.nolist
  __nk_load_c %1, %2
  call nk_buf_reserve
%endmacro
%macro buf_commit 2.nolist
  __nk_load_c %1, %2
  call nk_buf_commit
%endmacro

; buf_print B, FMT, args...  - like sprint, into the growing buffer
%macro buf_print 2-12.nolist
  %if %0 > 2
    __nk_push_args_rev %{3:-1}
  %endif
  __nk_check_arg %1
  push %1                                 ; buffer
  __nk_fmt_to_r11 %2
  pop rdi                                 ; buffer
  mov rsi, r11                            ; fmt
  mov rdx, rsp                            ; args
  mov ecx, %0 - 2                         ; nargs
  call nk_vbprint
  %if %0 > 2
    add rsp, 8 * (%0 - 2)
  %endif
%endmacro

%endif ; NASMKIT_BUF_INC
