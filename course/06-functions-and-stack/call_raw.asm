; call_raw.asm - a function with call and ret, following the C convention:
;   argument in rdi, result in rax, rbx/rbp/r12-r15 must survive the call
%include "fmt.inc"

section .text
global _start

; square(x) -> rax = x * x
square:
    mov rax, rdi
    imul rax, rdi
    ret                         ; pop the return address and jump there

; sum_of_squares(a, b) -> rax = a*a + b*b
sum_of_squares:
    push rbx                    ; we use rbx, so save the caller's value
    push r12
    mov r12, rsi                ; b: rsi is not kept across calls
    call square                 ; rax = a*a   (rdi already holds a)
    mov rbx, rax
    mov rdi, r12
    call square                 ; rax = b*b
    add rax, rbx
    pop r12                     ; restore in reverse order
    pop rbx
    ret

_start:
    mov rdi, 3
    mov rsi, 4
    call sum_of_squares         ; push the return address, jump
    print "3*3 + 4*4 = %d\n", rax
    sys_exit 0
