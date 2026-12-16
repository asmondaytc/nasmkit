; colors.asm - lesson 10: colour and style with ANSI escape sequences
; Each macro writes a few bytes such as ESC [ 3 1 m; the terminal does the rest.

%include "term_ansi.inc"

section .text
global _start

_start:
    term_bold
    print_lit "Styles:", 10
    term_reset
    print_lit "  "
    term_bold
    print_lit "bold"
    term_reset
    print_lit " "
    term_dim
    print_lit "dim"
    term_reset
    print_lit " "
    term_underline
    print_lit "underline"
    term_reset
    print_lit " "
    term_reverse
    print_lit "reverse"
    term_reset
    print_lit 10
    term_bold
    print_lit "Colours:", 10
    term_reset
    xor r12d, r12d
.next:
    print_lit "  "
    lea rax, [r12 + 30]             ; foreground 30..37
    term_sgr rax
    print_lit "text "
    lea rax, [r12 + 40]             ; background 40..47
    term_sgr rax
    print_lit "     "
    term_reset
    print_lit 10
    inc r12
    cmp r12, 8
    jb .next
    sys_exit 0
