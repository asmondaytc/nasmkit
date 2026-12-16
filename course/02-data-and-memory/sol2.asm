; sol2.asm - exercise 2: swap two numbers in memory
%include "io.inc"

section .data
a: dq 111
b: dq 222

section .text
global _start

_start:
    mov rax, [a]                        ; memory to memory is not possible:
    mov rcx, [b]                        ; go through registers
    mov [a], rcx
    mov [b], rax
    print_lit "a = "
    print_udec qword [a]
    print_lit ", b = "
    print_udec qword [b]
    print_nl
    sys_exit 0
