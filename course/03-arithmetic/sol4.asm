; sol4.asm - exercise 4: absolute value without a jump
;   cqo copies the sign bit of rax into all of rdx (0 or -1);
;   (x xor s) - s  is x when s = 0 and -x when s = -1
%include "io.inc"

section .text
global _start

%macro abs_of 1
    mov rax, %1
    cqo                         ; rdx = 0 or -1
    xor rax, rdx
    sub rax, rdx
    mov rbx, rax
    print_lit "|"
    print_sdec %1
    print_lit "| = "
    print_sdec rbx
    print_nl
%endmacro

_start:
    abs_of -25
    abs_of 25
    abs_of 0
    sys_exit 0
