; ex_bytes.asm - how a 64-bit number is stored: lowest byte first
%include "io.inc"

section .data
number: dq 0x1122334455667788

section .text
global _start

_start:
    print_hex qword [number]            ; the value
    print_nl
    xor ebx, ebx                        ; ebx = 0 (byte offset)
next:
    movzx eax, byte [number + rbx]      ; one byte, zero-extended to rax
    print_hex rax, 2
    print_lit " "
    inc rbx
    cmp rbx, 8
    jne next                            ; (loops come in lesson 4)
    print_nl
    sys_exit 0
