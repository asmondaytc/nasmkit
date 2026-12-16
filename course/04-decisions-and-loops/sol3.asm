; sol3.asm - exercise 3: Collatz steps from 27 down to 1
;   n even: n / 2; n odd: 3n + 1
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    mov rbx, 27             ; n
    xor r12d, r12d          ; steps
    xor r13d, r13d          ; largest value seen
    .while rbx != 1
        .if rbx u> r13
            mov r13, rbx
        .endif
        test rbx, 1
        .if zero
            shr rbx, 1      ; even: halve
        .else
            lea rbx, [rbx + rbx*2 + 1]  ; odd: 3n + 1 in one instruction
        .endif
        inc r12
    .endw
    print "27 reaches 1 after %d steps; the largest value is %d\n", r12, r13
    sys_exit 0
