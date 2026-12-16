; fizzbuzz.asm - the same with nasmkit's .while and .if
%include "proc.inc"

section .text
global _start

; remainder(a, b) -> rax = a mod b
proc remainder, a, b
    mov rax, [a]
    xor edx, edx
    div qword [b]
    mov rax, rdx
endproc

_start:
    mov rbx, 1
    .while rbx u<= 15
        invoke remainder, rbx, 15
        .if rax == 0
            print_lit "FizzBuzz"
        .else
            invoke remainder, rbx, 3
            mov r12, rax
            invoke remainder, rbx, 5
            .if r12 == 0
                print_lit "Fizz"
            .elseif rax == 0
                print_lit "Buzz"
            .else
                print_udec rbx
            .endif
        .endif
        print_nl
        inc rbx
    .endw
    sys_exit 0
