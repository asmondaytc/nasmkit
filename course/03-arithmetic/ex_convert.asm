; ex_convert.asm - Celsius to Fahrenheit with integers: F = C * 9 / 5 + 32
%include "io.inc"

section .text
global _start

; the same few lines for several values (a macro, so no loop is needed yet)
%macro show 1
    mov rax, %1
    imul rax, rax, 9
    cqo                         ; sign-extend for idiv: C can be negative
    mov rcx, 5
    idiv rcx
    add rax, 32
    mov rbx, rax
    print_sdec %1
    print_lit " C = "
    print_sdec rbx
    print_lit " F", 10
%endmacro

_start:
    show -40
    show 0
    show 37
    show 100
    sys_exit 0
