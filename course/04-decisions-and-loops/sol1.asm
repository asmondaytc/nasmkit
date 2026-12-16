; sol1.asm - exercise 1: a 5 x 5 multiplication table (nested loops)
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, 1                      ; row
    .while rbx u<= 5
        mov r12, 1                  ; column
        .while r12 u<= 5
            mov rax, rbx
            imul rax, r12
            print "%4d", rax
            inc r12
        .endw
        print_nl
        inc rbx
    .endw
    sys_exit 0
