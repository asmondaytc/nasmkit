; call_proc.asm - the same with proc, uses and invoke
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc square, x
    mov rax, [x]
    imul rax, rax
endproc

proc sum_of_squares, a, b
    uses rbx
    invoke square, qword [a]
    mov rbx, rax
    invoke square, qword [b]
    add rax, rbx
endproc

_start:
    invoke sum_of_squares, 3, 4
    print "3*3 + 4*4 = %d\n", rax
    sys_exit 0
