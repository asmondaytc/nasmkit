; =============================================================================
;  lib/curses.asm - runtime for the ncurses.inc macros               (nasmkit)
; =============================================================================
;  long nk_curses_start(void)   setlocale + initscr + cbreak + noecho +
;                               keypad + colors; installs nk_curses_cleanup
;                               as nk_exit_hook; rax = stdscr
;  void nk_curses_end(void)     endwin, and the exit hook is removed
;  void nk_curses_cleanup(void) endwin if curses is active (any time, also
;                               from the crash handler); rax = 0
;  long nk_curses_vprint(row, col, fmt, args*, nargs)
;                               format with nasmkit's formatter, then
;                               mvaddstr; rax = what mvaddstr returned
;  long nk_curses_key(void)     getch, sign-extended (ERR = -1)
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "ncurses.inc"

extern nk_vsprint, nk_exit_hook
extern setlocale

%define LC_ALL 6

section .bss
linebuf: resb 1024

section .rodata
empty: db 0

section .text
global nk_curses_start, nk_curses_end, nk_curses_cleanup
global nk_curses_vprint, nk_curses_key

nk_curses_start:
    push rbx
    ccall setlocale, LC_ALL, empty      ; UTF-8 text shows as characters
    ccall initscr
    mov rbx, rax
    ccall cbreak                        ; keys arrive at once
    ccall noecho                        ; and are not printed
    ccall keypad, rbx, TRUE             ; arrows and F keys as KEY_*
    ccall has_colors
    movzx eax, al                       ; bool
    .if eax != 0
        ccall start_color
        ccall use_default_colors        ; color -1 = the terminal's own
    .endif
    lea rax, [nk_curses_cleanup]
    mov [nk_exit_hook], rax             ; die / quit / a crash restore it
    mov rax, rbx
    pop rbx
    ret

nk_curses_end:
    mov qword [nk_exit_hook], 0
    ; fall through
nk_curses_cleanup:
    push rbp
    mov rbp, rsp
    and rsp, -16                        ; may be called with any alignment
    call isendwin
    test al, al                         ; a C bool: only al is defined
    jnz .done
    call endwin
.done:
    xor eax, eax
    leave
    ret

; nk_curses_vprint(rdi = row, rsi = col, rdx = fmt, rcx = args*, r8 = nargs)
nk_curses_vprint:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    lea rdi, [linebuf]
    mov esi, 1024
    ; rdx = fmt, rcx = args, r8 = nargs: nk_vsprint's order already
    call nk_vsprint
    lea rbx, [linebuf]
    ccall mvaddstr, r12, r13, rbx
    movsxd rax, eax
    pop r13
    pop r12
    pop rbx
    ret

nk_curses_key:
    push rbp
    mov rbp, rsp
    and rsp, -16
    call getch
    movsxd rax, eax
    leave
    ret
