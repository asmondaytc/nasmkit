; math.asm - lesson 11: libm functions take and return doubles in xmm0
; nk-libs: -lm

%include "proc.inc"
%include "fmt.inc"

extern sqrt, sin

section .data
step:   dq 0.5

section .text
global main

proc main
    uses rbx
    local x, r1
    print "%6s %10s %10s\n", "x", "sqrt(x)", "sin(x)"
    xorpd xmm0, xmm0
    movsd [x], xmm0
    xor ebx, ebx
    .while rbx < 9
        ccallf sqrt, {}, {qword [x]}    ; double sqrt(double): result in xmm0
        movsd [r1], xmm0
        ccallf sin, {}, {qword [x]}
        movq rax, xmm0                  ; print takes the bits of a double
        print "%6.2f %10.6f %10.6f\n", qword [x], qword [r1], rax
        movsd xmm0, [x]
        addsd xmm0, [step]
        movsd [x], xmm0
        inc rbx
    .endw
    return 0
endproc
