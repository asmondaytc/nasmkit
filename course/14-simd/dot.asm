; dot.asm - lesson 14: dot product of two float arrays with mulps/addps
; x . y = x0*y0 + x1*y1 + ...  Four products and four additions per step.
%include "fmt.inc"

section .data
xs: dd 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0
N   equ ($ - xs) / 4                    ; 10 floats
ys: dd 0.5, 0.5, 0.5, 0.5, 1.0, 1.0, 1.0, 1.0, 2.0, -3.0

section .text
global _start

_start:
    xorps xmm0, xmm0                    ; four partial sums
    xor ecx, ecx
.vector:
    lea eax, [ecx + 4]
    cmp eax, N
    ja .horizontal                      ; fewer than 4 left
    movups xmm1, [xs + rcx*4]
    movups xmm2, [ys + rcx*4]
    mulps xmm1, xmm2                    ; four products
    addps xmm0, xmm1                    ; added to the four partial sums
    add ecx, 4
    jmp .vector
.horizontal:                            ; xmm0 = {s0, s1, s2, s3}
    movhlps xmm1, xmm0                  ; xmm1 low half = {s2, s3}
    addps xmm0, xmm1                    ; lanes 0, 1: {s0+s2, s1+s3}
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55             ; lane 1 into every lane
    addss xmm0, xmm1                    ; lane 0 = s0+s1+s2+s3
.tail:                                  ; scalar: the last N % 4 elements
    cmp ecx, N
    jae .done
    movss xmm1, [xs + rcx*4]
    mulss xmm1, [ys + rcx*4]
    addss xmm0, xmm1
    inc ecx
    jmp .tail
.done:
    cvtss2sd xmm0, xmm0                 ; print takes doubles
    movq rax, xmm0
    print "dot = %.2f\n", rax
    sys_exit 0
