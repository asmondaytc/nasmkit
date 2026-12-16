; =============================================================================
;  lib/term.asm - runtime support for term_ansi.inc                 (nasmkit)
; =============================================================================
;  All routines follow the System V ABI: args in rdi, rsi; result in rax;
;  they preserve rbx, rbp, r12-r15 and only make system calls, so they need
;  no particular stack alignment and work with or without libc.
; =============================================================================

default rel
%include "syscalls.inc"

%define TCGETS   0x5401
%define TCSETS   0x5402
%define ICANON   0x0002
%define ECHO     0x0008
%define C_LFLAG  12             ; offset of c_lflag in kernel struct termios
%define C_CC     17             ; offset of c_cc[]
%define VTIME    5
%define VMIN     6

section .bss
nk_orig_termios: resb 64
nk_raw_termios:  resb 64
nk_have_orig:    resb 1
nk_keybuf:       resb 1
nk_outbuf:       resb 48

section .text
global nk_utoa, nk_term_goto, nk_term_sgr, nk_term_raw, nk_term_restore
global nk_read_key, nk_print_udec, nk_print_cstr, nk_strlen

; -----------------------------------------------------------------------------
; nk_utoa - write unsigned decimal of rax at [rdi]
;   in:  rax = value, rdi = destination
;   out: rdi = one past the last digit written
;   clobbers rax, rcx, rdx, rsi
; -----------------------------------------------------------------------------
nk_utoa:
    push rbx
    mov rbx, rsp
    sub rsp, 32                 ; scratch: digits are built backwards
    mov rsi, rbx
    mov ecx, 10
.digit:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz .digit
.copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    cmp rsi, rbx
    jne .copy
    mov rsp, rbx
    pop rbx
    ret

; write nk_outbuf .. rdi to stdout
nk_flush_outbuf:
    lea rsi, [nk_outbuf]
    mov rdx, rdi
    sub rdx, rsi
    mov edi, STDOUT
    mov eax, SYS_write
    syscall
    ret

; -----------------------------------------------------------------------------
; nk_term_goto(row, col) - ESC [ row ; col H
; -----------------------------------------------------------------------------
nk_term_goto:
    push rbx
    mov rbx, rsi
    mov rax, rdi
    lea rdi, [nk_outbuf]
    mov word [rdi], 0x5B1B      ; ESC '['
    add rdi, 2
    call nk_utoa
    mov byte [rdi], ';'
    inc rdi
    mov rax, rbx
    call nk_utoa
    mov byte [rdi], 'H'
    inc rdi
    call nk_flush_outbuf
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_term_sgr(n) - ESC [ n m
; -----------------------------------------------------------------------------
nk_term_sgr:
    mov rax, rdi
    lea rdi, [nk_outbuf]
    mov word [rdi], 0x5B1B
    add rdi, 2
    call nk_utoa
    mov byte [rdi], 'm'
    inc rdi
    jmp nk_flush_outbuf

; -----------------------------------------------------------------------------
; nk_print_udec(value)
; -----------------------------------------------------------------------------
nk_print_udec:
    mov rax, rdi
    lea rdi, [nk_outbuf]
    call nk_utoa
    jmp nk_flush_outbuf

; -----------------------------------------------------------------------------
; nk_strlen(ptr) -> rax
; -----------------------------------------------------------------------------
nk_strlen:
    mov rax, rdi
.scan:
    cmp byte [rax], 0
    je .end
    inc rax
    jmp .scan
.end:
    sub rax, rdi
    ret

; -----------------------------------------------------------------------------
; nk_print_cstr(ptr)
; -----------------------------------------------------------------------------
nk_print_cstr:
    call nk_strlen
    mov rsi, rdi
    mov rdx, rax
    mov edi, STDOUT
    mov eax, SYS_write
    syscall
    ret

; -----------------------------------------------------------------------------
; nk_term_raw() -> rax = 0, or -errno (e.g. stdin is not a terminal)
;   Turns off echo and line buffering on stdin; read returns each key.
; -----------------------------------------------------------------------------
nk_term_raw:
    mov edi, STDIN
    mov esi, TCGETS
    lea rdx, [nk_orig_termios]
    mov eax, SYS_ioctl
    syscall
    test rax, rax
    js .done
    mov byte [nk_have_orig], 1
    ; copy original -> raw
    lea rsi, [nk_orig_termios]
    lea rdi, [nk_raw_termios]
    mov ecx, 64
.copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec ecx
    jnz .copy
    and dword [nk_raw_termios + C_LFLAG], ~(ICANON | ECHO)
    mov byte [nk_raw_termios + C_CC + VMIN], 1
    mov byte [nk_raw_termios + C_CC + VTIME], 0
    mov edi, STDIN
    mov esi, TCSETS
    lea rdx, [nk_raw_termios]
    mov eax, SYS_ioctl
    syscall
.done:
    ret

; -----------------------------------------------------------------------------
; nk_term_restore() - undo nk_term_raw (safe to call if it was never used)
; -----------------------------------------------------------------------------
nk_term_restore:
    xor eax, eax
    cmp byte [nk_have_orig], 0
    je .done
    mov edi, STDIN
    mov esi, TCSETS
    lea rdx, [nk_orig_termios]
    mov eax, SYS_ioctl
    syscall
.done:
    ret

; -----------------------------------------------------------------------------
; nk_read_key() -> rax = byte read from stdin (0..255), or -1 on EOF/error
; -----------------------------------------------------------------------------
nk_read_key:
    xor edi, edi
    lea rsi, [nk_keybuf]
    mov edx, 1
    xor eax, eax                ; SYS_read
    syscall
    cmp rax, 1
    jne .fail
    movzx eax, byte [nk_keybuf]
    ret
.fail:
    mov rax, -1
    ret
