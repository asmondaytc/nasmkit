; {{NAME}}.asm - full-screen terminal program with ANSI escapes, no libc

%include "term_ansi.inc"

section .text
global _start

_start:
    term_alt_screen
    term_clear
    term_hide_cursor
    term_raw

    term_goto 1, 1
    term_bold
    print_lit "{{NAME}} - press q to quit"
    term_reset

.loop:
    read_key
    cmp rax, -1
    je .quit
    cmp rax, 'q'
    je .quit
    ; handle key in rax here
    jmp .loop

.quit:
    term_restore
    term_show_cursor
    term_main_screen
    sys_exit 0
