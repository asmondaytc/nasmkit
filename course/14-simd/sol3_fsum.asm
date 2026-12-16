; sol3_fsum.asm - lesson 14, exercise 3: the sum of an array of floats
; values[i] = (i + 1) / 1000 for i = 0..1002, so the exact sum is 503.506.
; Floats have about 7 significant digits; the order of the additions
; changes the rounding, so the scalar and the 4-lane sums differ a little.
%include "fmt.inc"

COUNT equ 1003

section .data
thousand: dd 1000.0

section .bss
values: resd COUNT

section .text
global _start

; print_float LABEL, xmm - show a float with 6 decimals
%macro print_float 2
    cvtss2sd xmm0, %2                   ; widen to a double for print
    movq rax, xmm0
    print "%-24s %.6f\n", %1, rax
%endmacro

_start:
    xor ecx, ecx
.fill:
    lea eax, [ecx + 1]
    cvtsi2ss xmm0, eax
    divss xmm0, [thousand]
    movss [values + rcx*4], xmm0
    inc ecx
    cmp ecx, COUNT
    jb .fill

    ; scalar: one float at a time, in order
    xorps xmm6, xmm6
    xor ecx, ecx
.scalar:
    addss xmm6, [values + rcx*4]
    inc ecx
    cmp ecx, COUNT
    jb .scalar
    print_float "scalar float sum:", xmm6

    ; packed: four running sums, then a horizontal sum, then the tail
    xorps xmm0, xmm0
    xor ecx, ecx
.vector:
    lea eax, [ecx + 4]
    cmp eax, COUNT
    ja .horizontal
    movups xmm1, [values + rcx*4]
    addps xmm0, xmm1
    add ecx, 4
    jmp .vector
.horizontal:
    movhlps xmm1, xmm0                  ; {s2, s3} into the low half
    addps xmm0, xmm1                    ; {s0+s2, s1+s3, ...}
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55             ; s1+s3 into lane 0
    addss xmm0, xmm1
.tail:
    cmp ecx, COUNT
    jae .done
    addss xmm0, [values + rcx*4]
    inc ecx
    jmp .tail
.done:
    movaps xmm7, xmm0
    print_float "4-lane float sum:", xmm7

    ; the same floats added up as doubles: much closer to exact
    xorpd xmm5, xmm5
    xor ecx, ecx
.double:
    cvtss2sd xmm0, [values + rcx*4]
    addsd xmm5, xmm0
    inc ecx
    cmp ecx, COUNT
    jb .double
    movq rax, xmm5
    print "%-24s %.6f\n", "double sum:", rax
    sys_exit 0
