; sol4.asm - exercise 4: the primes below 50, by trial division
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, 2                      ; candidate
    .while rbx u< 50
        mov r12, 2                  ; divisor
        mov r13, 1                  ; prime until proven otherwise
        .while 1
            mov rax, r12
            imul rax, r12
            .break rax u> rbx       ; only divisors up to the square root
            mov rax, rbx
            xor edx, edx
            div r12
            .if rdx == 0
                xor r13d, r13d
                .break
            .endif
            inc r12
        .endw
        .if r13
            print "%d ", rbx
        .endif
        inc rbx
    .endw
    print_nl
    sys_exit 0
