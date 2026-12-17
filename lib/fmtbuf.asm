; =============================================================================
;  lib/fmtbuf.asm - formatted output onto a growable buffer  (nasmkit)
; =============================================================================
;  long nk_vbprint(NkBuf *b, const char *fmt, const long *args, long nargs)
;      format onto the end of a growable buffer (buf.inc), growing it as
;      needed; rax = bytes appended
;
;  Apart from lib/fmt.asm so that print alone does not link buf, heap ...
;  The formatter (nk_fmt_format) calls back through Sink.grow.
; =============================================================================

%include "syscalls.inc"
%include "fmt_sink.inc"

section .text
global nk_vbprint
extern nk_fmt_format, nk_buf_reserve

; -----------------------------------------------------------------------------
; nk_vbprint(nkbuf, fmt, args, nargs) - the sink writes straight into the
;   NkBuf's memory and grows it when full (sink_grow)
; -----------------------------------------------------------------------------
nk_vbprint:
    push rbp
    mov rbp, rsp
    sub rsp, Sink_size
    and rsp, -16
    mov [rsp + Sink.nkbuf], rdi
    mov rax, [rdi + NKBUF_DATA]
    mov [rsp + Sink.buf], rax
    mov rax, [rdi + NKBUF_LEN]
    mov [rsp + Sink.len], rax
    mov rax, [rdi + NKBUF_CAP]
    mov [rsp + Sink.cap], rax
    mov qword [rsp + Sink.fd], SINK_GROW
    lea rax, [rel sink_grow]
    mov [rsp + Sink.grow], rax
    mov qword [rsp + Sink.total], 0
    mov qword [rsp + Sink.err], 0
    mov rdi, rsp
    call nk_fmt_format                  ; (sink, fmt, args, nargs)
    mov rdi, [rsp + Sink.nkbuf]
    mov rax, [rsp + Sink.len]
    mov [rdi + NKBUF_LEN], rax
    mov rax, [rsp + Sink.total]
    leave
    ret

; sink_grow(sink in rbx): make room in the NkBuf for more bytes; preserves
;   every register except rax (putc's promise)
sink_grow:
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov rdi, [rbx + Sink.nkbuf]
    mov rax, [rbx + Sink.len]
    mov [rdi + NKBUF_LEN], rax
    mov esi, 1
    call nk_buf_reserve                 ; grows (doubling) or stops the program
    mov rdi, [rbx + Sink.nkbuf]
    mov rax, [rdi + NKBUF_DATA]
    mov [rbx + Sink.buf], rax
    mov rax, [rdi + NKBUF_CAP]
    mov [rbx + Sink.cap], rax
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    ret

