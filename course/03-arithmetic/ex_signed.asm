; ex_signed.asm - the same bits, read as unsigned or as signed
%include "io.inc"

section .text
global _start

_start:
    mov rbx, -7
    print_lit "-7 as unsigned: "
    print_udec rbx
    print_nl
    print_lit "-7 as signed:   "
    print_sdec rbx
    print_nl
    print_lit "-7 in hex:      "
    print_hex rbx
    print_nl

    mov rax, -7                 ; signed division needs idiv and cqo
    cqo                         ; rdx:rax = -7 sign-extended to 128 bits
    mov rcx, 2
    idiv rcx                    ; rax = -3, rdx = -1 (rounds toward zero)
    mov rbx, rax
    mov r12, rdx
    print_lit "-7 / 2 = "
    print_sdec rbx
    print_lit " remainder "
    print_sdec r12
    print_nl
    sys_exit 0
