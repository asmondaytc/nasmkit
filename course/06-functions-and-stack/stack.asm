; stack.asm - push and pop: last in, first out; rsp moves by 8
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, rsp                ; remember where the stack is
    push 10
    push 20
    push 30
    mov rax, rbx
    sub rax, rsp
    print "after 3 pushes rsp moved down %d bytes\n", rax
    pop r12                     ; 30: the last one pushed
    pop r13                     ; 20
    pop r14                     ; 10
    mov rax, rbx
    sub rax, rsp
    print "popped %d, %d, %d; rsp moved %d bytes\n", r12, r13, r14, rax
    sys_exit 0
