; sol1_quadratic.asm - lesson 11, exercise 1: solve a x^2 + b x + c = 0
; Each input line holds a, b, c (any numbers C's strtod reads: 1, -3.5, 2e3).
; nk-libs: -lm

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

extern strtod

section .data
two:    dq 2.0
four:   dq 4.0

section .bss
rd:     resb NkReader_size
line:   resb 256
cursor: resq 1
end:    resq 1                          ; strtod tells where it stopped
coef:   resq 3                          ; a, b, c

section .text
global main

; parse3() -> rax = 1 if line[] holds three numbers (stored in coef)
proc parse3
    uses rbx, r12
    lea r12, [line]
    xor ebx, ebx
    .while rbx < 3
        invoke strtod, r12, end         ; xmm0 = the number
        .if qword [end] == r12          ; nothing read
            return 0
        .endif
        movsd [coef + rbx*8], xmm0
        mov r12, [end]
        inc rbx
    .endw
    return 1
endproc

proc solve
    local d, x1, x2
    movsd xmm0, [coef]                  ; a
    xorpd xmm1, xmm1
    .if xmm0 f== xmm1
        print "a is 0: not a quadratic equation\n"
        return 0
    .endif
    ; d = b*b - 4*a*c
    movsd xmm2, [coef + 8]
    mulsd xmm2, xmm2
    movsd xmm3, [four]
    mulsd xmm3, [coef]
    mulsd xmm3, [coef + 16]
    subsd xmm2, xmm3
    movsd [d], xmm2
    xorpd xmm1, xmm1
    .if xmm2 f< xmm1
        movq rax, xmm2
        print "no real roots (discriminant %f)\n", rax
        return 0
    .endif
    sqrtsd xmm2, xmm2                   ; sqrt(d)
    movsd xmm4, [two]
    mulsd xmm4, [coef]                  ; 2a
    xorpd xmm5, xmm5
    subsd xmm5, [coef + 8]              ; -b
    movsd xmm6, xmm5
    addsd xmm6, xmm2
    divsd xmm6, xmm4                    ; (-b + sqrt d) / 2a
    movsd [x1], xmm6
    subsd xmm5, xmm2
    divsd xmm5, xmm4                    ; (-b - sqrt d) / 2a
    movsd [x2], xmm5
    movsd xmm0, [d]
    xorpd xmm1, xmm1
    .if xmm0 f== xmm1
        print "one root: %f\n", qword [x1]
    .else
        print "roots: %f and %f\n", qword [x1], qword [x2]
    .endif
endproc

proc main
    uses rbx
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        invoke parse3
        .if rax
            print "%s: ", line
            invoke solve
        .else
            print "%s: need three numbers\n", line
        .endif
    .endw
    return 0
endproc
