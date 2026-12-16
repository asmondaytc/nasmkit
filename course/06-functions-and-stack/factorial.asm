; factorial.asm - recursion: every call gets its own stack frame
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc factorial, n
    .if qword [n] u<= 1
        return 1
    .endif
    mov rax, [n]
    dec rax
    invoke factorial, rax       ; (n-1)!
    imul rax, [n]               ; n * (n-1)!
endproc

_start:
    mov rbx, 1
    .while rbx u<= 20
        invoke factorial, rbx
        print "%2d! = %d\n", rbx, rax
        add rbx, 4
    .endw
    sys_exit 0
