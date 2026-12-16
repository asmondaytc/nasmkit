; sol4.asm - exercise 4: power(base, exp) by repeated squaring
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc power, base, exp
    uses rbx, r12
    mov rax, 1                  ; result
    mov rbx, [base]
    mov r12, [exp]
    .while r12 u> 0
        test r12, 1
        .if !zero
            imul rax, rbx       ; this bit of exp is 1: multiply in
        .endif
        imul rbx, rbx           ; base, base^2, base^4, ...
        shr r12, 1
    .endw
endproc

_start:
    invoke power, 2, 10
    print "2^10 = %d\n", rax
    invoke power, 3, 13
    print "3^13 = %d\n", rax
    invoke power, 7, 0
    print "7^0 = %d\n", rax
    sys_exit 0
