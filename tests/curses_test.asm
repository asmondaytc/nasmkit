; curses_test.asm - the ncurses.inc helpers: curses_start, mvprint (with
; UTF-8 and formats), colors, curses_size, curses_key, and that the
; terminal is given back by curses_end, by fail, and after a crash
%include "ncurses.inc"
%include "debug.inc"
section .text
global main
cfunc main
    crash_report
    curses_start
    curses_color 1, COLOR_GREEN, COLOR_DEFAULT
    curses_size
    mov r12, rax
    mov r13, rdx
    ccall attron, COLOR_PAIR(1) | A_BOLD
    mvprint 1, 2, "screen %d x %d", r12, r13
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    mvprint 3, 2, "héllo – %s %x %5d|", "text", 255, -42
    ccall refresh
    curses_key
    mov rbx, rax
    .if rbx == 'c'
        mov rax, [0]                    ; crash: the report must be readable
    .endif
    .if rbx == 'f'
        fail "stopped by fail"
    .endif
    curses_end
    print "key was %d\n", rbx
    xor eax, eax
    cret
