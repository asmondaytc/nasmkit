; calc.asm - a tiny program with procedures to test
%include "fmt.inc"
section .text
global _start
proc add2, a, b
    mov rax, [a]
    add rax, [b]
endproc
proc crash
    xor eax, eax
    mov rax, [rax]                      ; a null pointer
endproc
_start:
    invoke add2, 2, 3
    print "%d\n", rax
    sys_exit 0
