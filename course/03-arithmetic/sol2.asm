; sol2.asm - exercise 2: the average of three numbers, with its remainder
%include "io.inc"

section .text
global _start

_start:
    mov rax, 17
    add rax, 42
    add rax, 8                  ; sum = 67
    xor edx, edx
    mov rcx, 3
    div rcx                     ; 67 / 3 = 22 remainder 1
    mov rbx, rax                ; keep both results out of print's way
    mov r12, rdx
    print_lit "average: "
    print_udec rbx
    print_lit " remainder "
    print_udec r12
    print_nl
    sys_exit 0
