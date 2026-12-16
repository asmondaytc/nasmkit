; sol1.asm - exercise 1: max3(a, b, c)
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc max3, a, b, c
    mov rax, [a]
    .if rax < [b]
        mov rax, [b]
    .endif
    .if rax < [c]
        mov rax, [c]
    .endif
endproc

_start:
    invoke max3, 4, 17, -2
    print "%d\n", rax
    invoke max3, -9, -3, -5
    print "%d\n", rax
    sys_exit 0
