; doubles.asm - lesson 11: arithmetic and comparisons with doubles

%include "proc.inc"
%include "fmt.inc"

section .data
a:      dq 7.5
b:      dq 2.0
zero:   dq 0.0

section .bss
nan:    resq 1

section .text
global _start

_start:
    movsd xmm0, [a]                     ; xmm0 = 7.5
    movsd xmm1, xmm0
    addsd xmm1, [b]                     ; 9.5
    movsd xmm2, xmm0
    mulsd xmm2, [b]                     ; 15.0
    movsd xmm3, xmm0
    divsd xmm3, [b]                     ; 3.75
    sqrtsd xmm4, xmm0                   ; 2.7386...
    movq rax, xmm1
    movq rbx, xmm2
    movq r12, xmm3
    movq r13, xmm4
    print "a+b = %f  a*b = %f  a/b = %f  sqrt(a) = %f\n", rax, rbx, r12, r13

    ; integer <-> double
    mov rax, 22
    cvtsi2sd xmm5, rax                  ; 22.0
    divsd xmm5, [b]                     ; 11.0
    mulsd xmm5, [a]                     ; 82.5
    cvttsd2si rbx, xmm5                 ; 82: truncated toward zero
    movq rax, xmm5
    print "22 / 2 * 7.5 = %f, as an integer %d\n", rax, rbx

    ; comparisons: f< f<= f> f>= f== f!=
    movsd xmm0, [a]
    .if xmm0 f> qword [b]
        print "a > b\n"
    .endif
    ; 0.0 / 0.0 is NaN (not a number): every comparison with it is false
    movsd xmm6, [zero]
    divsd xmm6, [zero]
    movsd [nan], xmm6                   ; keep it: print may change xmm registers
    movq rax, xmm6
    print "0/0 = %f\n", rax
    movsd xmm6, [nan]
    .if xmm6 f== xmm6
        print "NaN == NaN\n"
    .else
        print "NaN is not even equal to itself\n"
    .endif
    movsd xmm6, [nan]
    .if xmm6 f!= xmm6
        print "NaN != NaN is true\n"
    .endif
    sys_exit 0
