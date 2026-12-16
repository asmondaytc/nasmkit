; =============================================================================
;  lib/buf.asm - growable byte buffer for buf.inc                    (nasmkit)
; =============================================================================
;  struct NkBuf { char *data; long len; long cap; }   (24 bytes; all zeros
;  is an empty buffer)
;
;  void  nk_buf_init(NkBuf *b, long cap)      empty; cap > 0 reserves now
;  void  nk_buf_free(NkBuf *b)                release; b is empty again
;  void  nk_buf_clear(NkBuf *b)               len = 0, memory kept
;  char *nk_buf_reserve(NkBuf *b, long n)     room for n more bytes;
;                                             -> data + len
;  void  nk_buf_commit(NkBuf *b, long n)      len += n (n <= cap - len)
;  void  nk_buf_add(NkBuf *b, const void *p, long n)   append n bytes (p may
;                                             point into b itself)
;  void  nk_buf_str(NkBuf *b, const char *s)  append a C string
;  void  nk_buf_byte(NkBuf *b, long c)        append one byte
;  void  nk_buf_udec(NkBuf *b, long n)        append unsigned decimal
;  void  nk_buf_sdec(NkBuf *b, long n)        append signed decimal
;  void  nk_buf_hex(NkBuf *b, long n, long w) append 0x + at least w hex digits
;  long  nk_buf_write(NkBuf *b, int fd)       write all; 0 or -errno
;  long  nk_buf_flush(NkBuf *b, int fd)       nk_buf_write, then len = 0
;  char *nk_buf_cstr(NkBuf *b)                NUL after the text; -> data
;  (formatted appending, nk_vbprint, is in lib/fmt.asm: it shares the
;  formatter with print)
;
;  Growing doubles the capacity (at least 64 bytes, at least what is
;  needed) with mem_realloc, so data may move. Out of memory stops the
;  program with a message (exit status 1).
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "buf.inc"

%define BUF_MIN 64

section .rodata
msg_oom:     db "nasmkit: out of memory (buf)", 10
msg_oom_len equ $ - msg_oom
msg_commit:  db "nasmkit: buf_commit: more bytes than buf_reserve made room for", 10
msg_commit_len equ $ - msg_commit
hexdigits:   db "0123456789abcdef"

section .text
global nk_buf_init, nk_buf_free, nk_buf_clear, nk_buf_reserve, nk_buf_commit
global nk_buf_add, nk_buf_str, nk_buf_byte, nk_buf_udec, nk_buf_sdec
global nk_buf_hex, nk_buf_write, nk_buf_flush, nk_buf_cstr
extern nk_mem_realloc, nk_mem_free, nk_mem_size, nk_mem_copy, nk_strlen, nk_exit

; stop the program: message in rsi, length in rdx
buf_fatal:
    mov edi, STDERR
    mov eax, SYS_write
    syscall
    mov edi, 1
    jmp nk_exit
buf_oom:
    lea rsi, [msg_oom]
    mov edx, msg_oom_len
    jmp buf_fatal

nk_buf_init:
    xor eax, eax
    mov [rdi + NkBuf.data], rax
    mov [rdi + NkBuf.len], rax
    mov [rdi + NkBuf.cap], rax
    test rsi, rsi
    jg nk_buf_reserve                   ; reserve cap bytes (tail call)
    ret

nk_buf_free:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + NkBuf.data]
    call nk_mem_free                    ; 0 is fine
    xor eax, eax
    mov [rbx + NkBuf.data], rax
    mov [rbx + NkBuf.len], rax
    mov [rbx + NkBuf.cap], rax
    pop rbx
    ret

nk_buf_clear:
    mov qword [rdi + NkBuf.len], 0
    ret

; -----------------------------------------------------------------------------
; nk_buf_reserve(b, n) -> rax = data + len, with cap - len >= n
; -----------------------------------------------------------------------------
nk_buf_reserve:
    mov rax, [rdi + NkBuf.len]
    mov rdx, rax
    add rdx, rsi                        ; needed = len + n
    jc buf_oom
    cmp rdx, [rdi + NkBuf.cap]
    ja .grow
    add rax, [rdi + NkBuf.data]
    ret
.grow:
    push rbx
    mov rbx, rdi
    mov rsi, [rbx + NkBuf.cap]
    add rsi, rsi                        ; double
    jc .need
    cmp rsi, rdx
    jae .min
.need:
    mov rsi, rdx
.min:
    cmp rsi, BUF_MIN
    jae .alloc
    mov esi, BUF_MIN
.alloc:
    mov rdi, [rbx + NkBuf.data]
    call nk_mem_realloc
    test rax, rax
    jz buf_oom
    mov [rbx + NkBuf.data], rax
    mov rdi, rax
    call nk_mem_size                    ; the block may hold a little more
    mov [rbx + NkBuf.cap], rax
    mov rax, [rbx + NkBuf.data]
    add rax, [rbx + NkBuf.len]
    pop rbx
    ret

nk_buf_commit:
    mov rax, [rdi + NkBuf.cap]
    sub rax, [rdi + NkBuf.len]
    cmp rsi, rax
    ja .too_many                        ; (unsigned: a negative n too)
    add [rdi + NkBuf.len], rsi
    ret
.too_many:
    lea rsi, [msg_commit]
    mov edx, msg_commit_len
    jmp buf_fatal

; -----------------------------------------------------------------------------
; nk_buf_add(b, p, n)
; -----------------------------------------------------------------------------
nk_buf_add:
    test rdx, rdx
    jz .done
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rbx, rdi
    mov r12, rsi                        ; p
    mov r13, rdx                        ; n
    ; p inside our own memory? keep it as an offset: growing may move it
    mov r14, -1
    mov rax, [rbx + NkBuf.data]
    test rax, rax
    jz .reserve
    mov rcx, r12
    sub rcx, rax
    jb .reserve
    cmp rcx, [rbx + NkBuf.cap]
    jae .reserve
    mov r14, rcx                        ; offset of p in data
.reserve:
    mov rdi, rbx
    mov rsi, r13
    call nk_buf_reserve                 ; rax = destination
    test r14, r14
    js .copy
    mov r12, [rbx + NkBuf.data]
    add r12, r14
.copy:
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    call nk_mem_copy
    add [rbx + NkBuf.len], r13
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
.done:
    ret

nk_buf_str:
    push rdi
    mov rdi, rsi
    call nk_strlen                      ; changes only rax
    mov rdx, rax
    pop rdi
    jmp nk_buf_add

nk_buf_byte:
    push rbx
    push rsi
    mov rbx, rdi
    mov esi, 1
    call nk_buf_reserve
    pop rsi
    mov [rax], sil
    inc qword [rbx + NkBuf.len]
    pop rbx
    ret

; -----------------------------------------------------------------------------
; numbers: digits built backwards in a stack buffer, then nk_buf_add
; -----------------------------------------------------------------------------
nk_buf_udec:
    xor ecx, ecx                        ; no sign
    jmp put_dec
nk_buf_sdec:
    xor ecx, ecx
    test rsi, rsi
    jns put_dec
    neg rsi                             ; INT64_MIN stays 2^63 unsigned: ok
    mov ecx, '-'
; rdi = b, rsi = magnitude, ecx = sign char or 0
put_dec:
    sub rsp, 40
    mov rax, rsi
    lea rsi, [rsp + 32]                 ; end of the digits
    mov r8, rsi
    mov r9d, 10
.digit:
    xor edx, edx
    div r9
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz .digit
    test ecx, ecx
    jz .add
    dec rsi
    mov [rsi], cl
.add:
    mov rdx, r8
    sub rdx, rsi
    call nk_buf_add
    add rsp, 40
    ret

nk_buf_hex:
    sub rsp, 40
    mov rax, rsi
    mov rcx, rdx                        ; minimum digits
    cmp rcx, 16
    jle .w_ok
    mov ecx, 16
.w_ok:
    lea r10, [hexdigits]
    lea rsi, [rsp + 32]
    mov r8, rsi
.digit:
    mov edx, eax
    and edx, 15
    mov dl, [r10 + rdx]
    dec rsi
    mov [rsi], dl
    shr rax, 4
    dec rcx
    test rax, rax
    jnz .digit
    test rcx, rcx
    jg .digit                           ; zeros up to the minimum
    sub rsi, 2
    mov word [rsi], "0x"
    mov rdx, r8
    sub rdx, rsi
    call nk_buf_add
    add rsp, 40
    ret

; -----------------------------------------------------------------------------
; nk_buf_write(b, fd) -> 0 or -errno
; -----------------------------------------------------------------------------
nk_buf_write:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, [rbx + NkBuf.data]         ; next byte
    mov r13, [rbx + NkBuf.len]          ; bytes left
    movsxd rdi, esi
.again:
    xor eax, eax
    test r13, r13
    jz .done
    mov rsi, r12
    mov rdx, r13
    mov eax, SYS_write
    syscall
    cmp rax, -EINTR
    je .again                           ; a signal: try again
    test rax, rax
    js .done                            ; -errno
    jz .stuck
    add r12, rax
    sub r13, rax
    jmp .again
.stuck:
    mov rax, -EIO                       ; wrote nothing and no error: give up
.done:
    pop r13
    pop r12
    pop rbx
    ret

nk_buf_flush:
    push rdi
    call nk_buf_write
    pop rdi
    mov qword [rdi + NkBuf.len], 0
    ret

nk_buf_cstr:
    push rbx
    mov rbx, rdi
    mov esi, 1
    call nk_buf_reserve
    mov byte [rax], 0
    mov rax, [rbx + NkBuf.data]
    pop rbx
    ret
