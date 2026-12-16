; sol2.asm - exercise 2: the sum of 1..100, and of the even numbers only
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    xor ebx, ebx            ; sum of all
    xor r12d, r12d          ; sum of the even ones
    mov rcx, 1
    .while rcx u<= 100
        add rbx, rcx
        test rcx, 1         ; lowest bit 0 = even
        .if zero
            add r12, rcx
        .endif
        inc rcx
    .endw
    print "1 + 2 + ... + 100 = %d\neven numbers only = %d\n", rbx, r12
    sys_exit 0
