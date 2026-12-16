; sol1.asm - exercise 1: 100000 seconds as hours, minutes, seconds
%include "io.inc"

section .text
global _start

_start:
    mov rax, 100000
    xor edx, edx
    mov rcx, 3600
    div rcx                     ; rax = hours, rdx = seconds left
    mov rbx, rax                ; hours
    mov rax, rdx
    xor edx, edx
    mov rcx, 60
    div rcx                     ; rax = minutes, rdx = seconds
    mov r12, rax                ; minutes
    mov r13, rdx                ; seconds
    print_udec rbx
    print_lit " h "
    print_udec r12
    print_lit " min "
    print_udec r13
    print_lit " s", 10
    sys_exit 0
