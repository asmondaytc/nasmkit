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

; =============================================================================
;  Key codes and line input
; =============================================================================
%define TK_UP     0x101
%define TK_DOWN   0x102
%define TK_RIGHT  0x103
%define TK_LEFT   0x104
%define TK_HOME   0x105
%define TK_END    0x106
%define TK_INSERT 0x107
%define TK_DELETE 0x108
%define TK_PGUP   0x109
%define TK_PGDN   0x10A
%define ESC_WAIT_MS 30          ; how long a lone Esc waits for more bytes

global nk_read_keycode, nk_term_read_line

; byte_ready(): ZF = 0 if a byte arrives on stdin within ESC_WAIT_MS
byte_ready:
    sub rsp, 8
    mov dword [rsp], 0                  ; struct pollfd { fd = 0,
    mov word [rsp + 4], POLLIN          ;   events = POLLIN, revents }
    mov word [rsp + 6], 0
    mov rdi, rsp
    mov esi, 1
    mov edx, ESC_WAIT_MS
    mov eax, SYS_poll
    syscall
    add rsp, 8
    cmp rax, 0
    jle .no
    test eax, eax                       ; ZF = 0
    ret
.no:
    cmp eax, eax                        ; ZF = 1
    ret

; -----------------------------------------------------------------------------
; nk_read_keycode() -> rax = byte (0..255), TK_* for arrow/editing keys,
;   27 for a lone Esc, -1 at end of input. Decodes ESC [ X, ESC O X and
;   ESC [ n ~ sequences; unknown sequences are skipped.
; -----------------------------------------------------------------------------
nk_read_keycode:
    push rbx
.again:
    call nk_read_key
    cmp rax, 27
    jne .ret
    call byte_ready
    jz .lone_esc
    call nk_read_key
    cmp rax, '['
    je .csi
    cmp rax, 'O'
    je .ss3
    mov eax, 27                         ; Esc then another key: report Esc
    jmp .ret
.ss3:
    call nk_read_key                    ; ESC O A..D / H / F
    jmp .letter
.csi:
    call nk_read_key
    cmp rax, '0'
    jb .letter
    cmp rax, '9'
    ja .letter
    ; ESC [ digits ~ : number in rbx
    lea rbx, [rax - '0']
.digits:
    call nk_read_key
    cmp rax, '0'
    jb .tilde
    cmp rax, '9'
    ja .tilde
    imul rbx, rbx, 10
    lea rbx, [rbx + rax - '0']
    jmp .digits
.tilde:
    cmp rax, '~'
    jne .skip_rest
    cmp rbx, 1
    je .home
    cmp rbx, 7
    je .home
    cmp rbx, 4
    je .end
    cmp rbx, 8
    je .end
    cmp rbx, 2
    je .insert
    cmp rbx, 3
    je .delete
    cmp rbx, 5
    je .pgup
    cmp rbx, 6
    je .pgdn
    jmp .again                          ; F-keys etc.: ignored
.skip_rest:                             ; e.g. ESC [ 1 ; 5 C: skip to the final byte
    cmp rax, 0x40
    jb .skip_more
    cmp rax, 0x7E
    jbe .again
.skip_more:
    cmp rax, -1
    je .ret
    call nk_read_key
    jmp .skip_rest
.letter:
    cmp rax, 'A'
    je .up
    cmp rax, 'B'
    je .down
    cmp rax, 'C'
    je .right
    cmp rax, 'D'
    je .left
    cmp rax, 'H'
    je .home
    cmp rax, 'F'
    je .end
    cmp rax, -1
    je .ret
    jmp .again
.up:     mov eax, TK_UP
         jmp .ret
.down:   mov eax, TK_DOWN
         jmp .ret
.right:  mov eax, TK_RIGHT
         jmp .ret
.left:   mov eax, TK_LEFT
         jmp .ret
.home:   mov eax, TK_HOME
         jmp .ret
.end:    mov eax, TK_END
         jmp .ret
.insert: mov eax, TK_INSERT
         jmp .ret
.delete: mov eax, TK_DELETE
         jmp .ret
.pgup:   mov eax, TK_PGUP
         jmp .ret
.pgdn:   mov eax, TK_PGDN
         jmp .ret
.lone_esc:
    mov eax, 27
.ret:
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_term_read_line(buf, size) -> rax = length (text NUL-terminated in buf),
;   or -1 if Esc was pressed or input ended. For raw mode (term_raw): echoes
;   printable characters itself, Backspace deletes, Enter finishes, other
;   keys are ignored. Holds at most size-1 characters.
; -----------------------------------------------------------------------------
nk_term_read_line:
    test rsi, rsi
    jg .size_ok
    mov rax, -1                         ; no room even for the NUL
    ret
.size_ok:
    push rbx
    push r12
    push r13
    mov rbx, rdi                        ; buf
    lea r12, [rsi - 1]                  ; max characters
    xor r13d, r13d                      ; length
.key:
    call nk_read_keycode
    cmp rax, -1
    je .cancel
    cmp rax, 27
    je .cancel
    cmp rax, 10
    je .done
    cmp rax, 13
    je .done
    cmp rax, 127
    je .backspace
    cmp rax, 8
    je .backspace
    cmp rax, 32
    jb .key                             ; other control keys
    cmp rax, 0xFF
    ja .key                             ; arrows etc.
    cmp r13, r12
    jae .key                            ; full
    mov [rbx + r13], al
    inc r13
    lea rsi, [rbx + r13 - 1]            ; echo it
    mov edx, 1
    mov edi, STDOUT
    mov eax, SYS_write
    syscall
    jmp .key
.backspace:
    test r13, r13
    jz .key
    dec r13
    lea rsi, [bs_seq]
    mov edx, 3
    mov edi, STDOUT
    mov eax, SYS_write
    syscall
    jmp .key
.done:
    mov byte [rbx + r13], 0
    mov rax, r13
    jmp .ret
.cancel:
    mov byte [rbx + r13], 0
    mov rax, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

section .rodata
bs_seq: db 8, ' ', 8                    ; back, blank, back

section .text
global nk_term_size
; -----------------------------------------------------------------------------
; nk_term_size() -> rax = rows, rdx = columns of the terminal on stdout
;   (24 x 80 if stdout is not a terminal)
; -----------------------------------------------------------------------------
nk_term_size:
    sub rsp, 8                          ; struct winsize { rows, cols, x, y }
    mov edi, STDOUT
    mov esi, 0x5413                     ; TIOCGWINSZ
    mov rdx, rsp
    mov eax, SYS_ioctl
    syscall
    test rax, rax
    jnz .default
    movzx eax, word [rsp]
    movzx edx, word [rsp + 2]
    test eax, eax
    jz .default
    add rsp, 8
    ret
.default:
    mov eax, 24
    mov edx, 80
    add rsp, 8
    ret
