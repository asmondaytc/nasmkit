; =============================================================================
;  lib/term.asm - runtime support for term_ansi.inc                 (nasmkit)
; =============================================================================
;  All routines follow the System V ABI: args in rdi, rsi; result in rax;
;  they preserve rbx, rbp, r12-r15 and only make system calls, so they need
;  no particular stack alignment and work with or without libc.
; =============================================================================

%include "syscalls.inc"

%define TCGETS   0x5401
%define TCSETS   0x5402
%define ICANON   0x0002
%define ECHO     0x0008
%define C_LFLAG  12             ; offset of c_lflag in kernel struct termios
%define C_CC     17             ; offset of c_cc[]
%define VTIME    5
%define VMIN     6

section .rodata
seq_reset:       db 27, "[0m"
seq_reset_len    equ $ - seq_reset
seq_show_cursor: db 27, "[?25h"
seq_show_cursor_len equ $ - seq_show_cursor
seq_main_screen: db 27, "[?1049l"
seq_main_screen_len equ $ - seq_main_screen
handled_signals: db SIGINT, SIGTERM, SIGHUP, SIGQUIT, 0

section .data
term_sigaction:                 ; struct kernel_sigaction
    dq nk_term_on_signal        ; sa_handler
    dq 0xC4000000               ; sa_flags: SA_RESETHAND | SA_NODEFER | SA_RESTORER
    dq nk_sig_restorer          ; sa_restorer: x86-64 Linux requires one
    dq 0                        ; sa_mask
; set by the term_hide_cursor / term_alt_screen macros, read by cleanup
nk_term_cursor_hidden: db 0
nk_term_alt:           db 0

section .bss
nk_orig_termios: resb 64
nk_raw_termios:  resb 64
nk_have_orig:    resb 1
nk_keybuf:       resb 1
nk_outbuf:       resb 48

section .text
global nk_term_goto, nk_term_sgr, nk_term_raw, nk_term_restore, nk_read_key
global nk_term_cleanup, nk_term_cursor_hidden, nk_term_alt
extern nk_utoa, nk_exit_hook    ; lib/io.asm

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
; nk_term_raw() -> rax = 0, or -errno (e.g. -ENOTTY: stdin is not a terminal)
;   Turns off echo and line buffering on stdin; read returns each key.
;   The first call saves the terminal's original settings; later calls (until
;   nk_term_restore) keep that saved copy. It also arranges for the terminal
;   to be restored if the program ends through die/fail/quit (nk_exit_hook)
;   or is killed by SIGINT, SIGTERM, SIGHUP or SIGQUIT (unless the program
;   already has its own handler for that signal).
; -----------------------------------------------------------------------------
nk_term_raw:
    cmp byte [nk_have_orig], 0
    jne .apply
    mov edi, STDIN
    mov esi, TCGETS
    lea rdx, [nk_orig_termios]
    mov eax, SYS_ioctl
    syscall
    test rax, rax
    js .done
    mov byte [nk_have_orig], 1
    lea rax, [nk_term_cleanup]
    mov [nk_exit_hook], rax
    call install_signal_handlers
.apply:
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
;   rax = 0 or -errno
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
    mov byte [nk_have_orig], 0
.done:
    ret

; -----------------------------------------------------------------------------
; nk_term_cleanup() - put the terminal back the way the program found it:
;   original termios (if term_raw is active), attributes reset, cursor shown
;   (if term_hide_cursor was used), main screen (if term_alt_screen was used).
;   Installed as nk_exit_hook by nk_term_raw; safe to call any time.
; -----------------------------------------------------------------------------
nk_term_cleanup:
    call nk_term_restore
    lea rsi, [seq_reset]
    mov edx, seq_reset_len
    call write_stdout
    cmp byte [nk_term_cursor_hidden], 0
    je .cursor_ok
    mov byte [nk_term_cursor_hidden], 0
    lea rsi, [seq_show_cursor]
    mov edx, seq_show_cursor_len
    call write_stdout
.cursor_ok:
    cmp byte [nk_term_alt], 0
    je .done
    mov byte [nk_term_alt], 0
    lea rsi, [seq_main_screen]
    mov edx, seq_main_screen_len
    call write_stdout
.done:
    ret

write_stdout:                   ; rsi = bytes, rdx = length
    mov edi, STDOUT
    mov eax, SYS_write
    syscall
    ret

; Signal handler: clean up, then die from the same signal so the parent
; (the shell) sees the normal "killed by SIGINT" result.
; Installed with SA_RESETHAND | SA_NODEFER (and SA_RESTORER, see below): the
; disposition is back to the
; default by the time we re-raise, and the re-raised signal is not blocked.
nk_term_on_signal:
    mov ebx, edi                ; never returns
    call nk_term_cleanup
    mov eax, SYS_getpid
    syscall
    mov rdi, rax
    mov esi, ebx
    mov eax, SYS_kill
    syscall
    lea edi, [rbx + 128]        ; not reached normally
    mov eax, SYS_exit_group
    syscall

; The kernel will not deliver a signal on x86-64 without SA_RESTORER (it
; raises SIGSEGV instead), even though this handler never returns.
nk_sig_restorer:
    mov eax, 15                 ; SYS_rt_sigreturn
    syscall

%define SYS_rt_sigaction 13
%define SA_NODEFER      0x40000000
%define SA_RESETHAND    0x80000000

; install nk_term_on_signal for the signals that usually end a TUI program,
; but only where the current disposition is the default (SIG_DFL = 0)
install_signal_handlers:
    push rbx
    sub rsp, 32                 ; struct kernel_sigaction (old)
    lea rbx, [handled_signals]
.next:
    movzx edi, byte [rbx]
    test edi, edi
    jz .done
    mov esi, 0                  ; query only
    mov rdx, rsp
    mov r10d, 8                 ; sizeof(sigset_t) in the kernel ABI
    mov eax, SYS_rt_sigaction
    syscall
    test rax, rax
    jnz .skip
    cmp qword [rsp], 0          ; sa_handler == SIG_DFL ?
    jne .skip
    movzx edi, byte [rbx]
    lea rsi, [term_sigaction]
    xor edx, edx
    mov r10d, 8
    mov eax, SYS_rt_sigaction
    syscall
.skip:
    inc rbx
    jmp .next
.done:
    add rsp, 32
    pop rbx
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
