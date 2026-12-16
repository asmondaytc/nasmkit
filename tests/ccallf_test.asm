; nk-libs: -lm
; ccallf_test.asm - double arguments in every accepted form; see run.sh
%include "ccall.inc"
%include "io.inc"
%define HALF 0.5
extern printf, pow
cstr fmt, "%d %.2f %.2f %.2f %d %.3f", 10
cstr fmt2, "pow=%.1f", 10
section .data
val: dq 7.25
section .text
global main
cfunc main
    mov rax, 3
    cvtsi2sd xmm5, rax
    mov rbx, val
    ccallf printf, {fmt, 11, 22}, {xmm5, qword [rbx], -HALF, 0.125}
    ccallf pow, {}, {2.0, 10.0}
    ccallf printf, {fmt2}, {xmm0}
    xor eax, eax
cret
