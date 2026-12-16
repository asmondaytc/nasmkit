; sol3.asm - exercise 3: the bytes of a dd (32-bit) value in memory order
%include "io.inc"

section .data
value: dd 0xDEADBEEF

section .text
global _start

_start:
    movzx eax, byte [value]
    print_hex rax, 2
    print_lit " "
    movzx eax, byte [value + 1]
    print_hex rax, 2
    print_lit " "
    movzx eax, byte [value + 2]
    print_hex rax, 2
    print_lit " "
    movzx eax, byte [value + 3]
    print_hex rax, 2
    print_nl
    sys_exit 0
