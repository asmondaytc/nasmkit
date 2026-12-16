; ex_flags.asm - carry and overflow, made visible with setc / seto
%include "io.inc"

section .text
global _start

_start:
    mov al, 200
    add al, 100                 ; 300 does not fit in 8 bits: carry
    setc bl                     ; bl = 1 if the carry flag is set
    movzx r12d, al              ; the 8-bit result, in a register print keeps
    movzx ebx, bl
    print_lit "200 + 100 in 8 bits = "
    print_udec r12
    print_lit "  carry = "
    print_udec rbx
    print_nl

    mov al, 100
    add al, 100                 ; 200 is fine unsigned, but -56 signed: overflow
    seto bl                     ; bl = 1 if the overflow flag is set
    movsx r12, al               ; read the result as signed
    movzx ebx, bl
    print_lit "100 + 100 as signed 8-bit = "
    print_sdec r12
    print_lit "  overflow = "
    print_udec rbx
    print_nl

    mov rax, 5
    sub rax, 5                  ; result 0: the zero flag
    setz bl
    movzx ebx, bl
    print_lit "5 - 5: zero flag = "
    print_udec rbx
    print_nl
    sys_exit 0
