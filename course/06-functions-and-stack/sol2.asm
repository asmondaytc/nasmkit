; sol2.asm - exercise 2: Fibonacci, recursively and with a loop
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

proc fib_rec, n
    uses rbx
    .if qword [n] u< 2
        return [n]
    .endif
    mov rax, [n]
    dec rax
    invoke fib_rec, rax
    mov rbx, rax                ; fib(n-1), kept in rbx across the next call
    mov rax, [n]
    sub rax, 2
    invoke fib_rec, rax
    add rax, rbx
endproc

proc fib_loop, n
    xor eax, eax                ; fib(0)
    mov rdx, 1                  ; fib(1)
    mov rcx, [n]
    .while rcx u> 0
        lea r8, [rax + rdx]
        mov rax, rdx
        mov rdx, r8
        dec rcx
    .endw
endproc

_start:
    invoke fib_rec, 20
    print "fib(20) recursive: %d\n", rax
    invoke fib_loop, 90
    print "fib(90) with a loop: %d\n", rax
    sys_exit 0
