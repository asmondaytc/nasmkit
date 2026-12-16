; sol1_powers.asm - lesson 8, exercise 1: n, n squared, n cubed, n cubed in hex

%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    print "%4s %6s %8s %10s\n", "n", "n^2", "n^3", "n^3 (hex)"
    mov rbx, 1
    .while rbx <= 12
        mov rax, rbx
        imul rax, rbx           ; n^2
        mov rcx, rax
        imul rcx, rbx           ; n^3
        print "%4d %6d %8d   0x%06x\n", rbx, rax, rcx, rcx
        inc rbx
    .endw
    sys_exit 0
