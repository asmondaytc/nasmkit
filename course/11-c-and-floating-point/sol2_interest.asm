; sol2_interest.asm - lesson 11, exercise 2: money growing at 5% a year
; Doubles all the way; the table shows each year's balance and interest.

%include "proc.inc"
%include "fmt.inc"

section .data
balance: dq 1000.0
rate:    dq 0.05
double_at: dq 2000.0

section .text
global _start

_start:
    print "%4s %12s %10s\n", "year", "balance", "interest"
    mov rbx, 1
    xor r12d, r12d                      ; the year it doubled
    .while rbx <= 15
        movsd xmm0, [balance]
        movsd xmm1, xmm0
        mulsd xmm1, [rate]              ; this year's interest
        addsd xmm0, xmm1
        movsd [balance], xmm0
        movq rax, xmm1
        print "%4d %12.2f %10.2f\n", rbx, qword [balance], rax
        movsd xmm0, [balance]
        .if r12 == 0 && xmm0 f>= qword [double_at]
            mov r12, rbx
        .endif
        inc rbx
    .endw
    print "the money doubled in year %d\n", r12
    sys_exit 0
