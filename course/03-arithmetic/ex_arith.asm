; ex_arith.asm - the four basic operations
%include "io.inc"

section .text
global _start

_start:
    mov rax, 17
    add rax, 25                 ; rax = 42
    mov rbx, rax                ; keep it in rbx: print_lit changes rax
    print_lit "17 + 25 = "
    print_udec rbx
    print_nl

    mov rax, 100
    sub rax, 58                 ; rax = 42
    mov rbx, rax
    print_lit "100 - 58 = "
    print_udec rbx
    print_nl

    mov rax, 6
    imul rax, rax, 7            ; rax = rax * 7 = 42
    mov rbx, rax
    print_lit "6 * 7 = "
    print_udec rbx
    print_nl

    mov rax, 100                ; div divides rdx:rax (128 bits) by the operand
    xor edx, edx                ; so the high half must be 0 first
    mov rcx, 7
    div rcx                     ; rax = quotient 14, rdx = remainder 2
    mov rbx, rax                ; save both: printing changes rax and rdx
    mov r12, rdx
    print_lit "100 / 7 = "
    print_udec rbx
    print_lit " remainder "
    print_udec r12
    print_nl
    sys_exit 0
