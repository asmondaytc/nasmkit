; sol3.asm - exercise 3: does a multiplication overflow 64 bits?
%include "io.inc"

section .text
global _start

_start:
    mov rax, 3000000000         ; 3e9
    imul rax, rax, 1000         ; 3e12: fits
    seto bl
    movzx ebx, bl
    print_lit "3e9 * 1000:   overflow = "
    print_udec rbx
    print_nl
    mov rax, 3000000000
    mov rcx, 4000000000
    imul rax, rcx               ; 1.2e19 > 9.2e18: does not fit signed
    seto bl
    movzx ebx, bl
    print_lit "3e9 * 4e9:    overflow = "
    print_udec rbx
    print_nl
    sys_exit 0
