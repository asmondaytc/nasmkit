; fcond_test.asm - f< f<= f> f>= f== f!= on 1, 2, -0, 0, NaN, inf (generated); compare with fcond_test.expected
%include "proc.inc"
%include "fmt.inc"
section .data
v0: dq 1.0
v1: dq 2.0
v2: dq -0.0
v3: dq 0.0
v4: dq __?QNaN?__
v5: dq __?Infinity?__
section .text
global _start
_start:
    movsd xmm2, [v0]
    movsd xmm3, [v0]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f< qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v0]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v0]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f> qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v0]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v0]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f== qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v0]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v1]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f< qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v1]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v1]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f> qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v1]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v1]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f== qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v1]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v2]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f< qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v2]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v2]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f> qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v2]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v2]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f== qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v2]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v3]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f< qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v3]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v3]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f> qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v3]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v3]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f== qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v3]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v4]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f< qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v4]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v4]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f> qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v4]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v4]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f== qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v4]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v5]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f< qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v5]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v5]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f> qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v5]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v5]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f== qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v0]
    movsd xmm3, [v5]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v0]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v0]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f< qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v0]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v0]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f> qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v0]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v0]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f== qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v0]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v1]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f< qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v1]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v1]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f> qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v1]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v1]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f== qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v1]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v2]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f< qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v2]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v2]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f> qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v2]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v2]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f== qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v2]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v3]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f< qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v3]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v3]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f> qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v3]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v3]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f== qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v3]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v4]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f< qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v4]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v4]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f> qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v4]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v4]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f== qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v4]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v5]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f< qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v5]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v5]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f> qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v5]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v5]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f== qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v1]
    movsd xmm3, [v5]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v1]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v0]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f< qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v0]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v0]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f> qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v0]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v0]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f== qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v0]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v1]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f< qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v1]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v1]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f> qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v1]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v1]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f== qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v1]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v2]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f< qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v2]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v2]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f> qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v2]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v2]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f== qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v2]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v3]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f< qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v3]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v3]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f> qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v3]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v3]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f== qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v3]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v4]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f< qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v4]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v4]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f> qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v4]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v4]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f== qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v4]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v5]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f< qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v5]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v5]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f> qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v5]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v5]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f== qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v2]
    movsd xmm3, [v5]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v2]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v0]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f< qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v0]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v0]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f> qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v0]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v0]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f== qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v0]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v1]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f< qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v1]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v1]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f> qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v1]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v1]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f== qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v1]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v2]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f< qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v2]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v2]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f> qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v2]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v2]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f== qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v2]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v3]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f< qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v3]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v3]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f> qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v3]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v3]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f== qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v3]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v4]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f< qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v4]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v4]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f> qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v4]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v4]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f== qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v4]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v5]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f< qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v5]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v5]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f> qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v5]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v5]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f== qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v3]
    movsd xmm3, [v5]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v3]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v0]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f< qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v0]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v0]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f> qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v0]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v0]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f== qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v0]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v1]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f< qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v1]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v1]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f> qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v1]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v1]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f== qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v1]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v2]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f< qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v2]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v2]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f> qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v2]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v2]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f== qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v2]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v3]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f< qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v3]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v3]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f> qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v3]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v3]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f== qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v3]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v4]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f< qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v4]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v4]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f> qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v4]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v4]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f== qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v4]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v5]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f< qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v5]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v5]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f> qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v5]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v5]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f== qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v4]
    movsd xmm3, [v5]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v4]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v0]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f< qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v0]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v0]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f> qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v0]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v0]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f== qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v0]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v0]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v1]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f< qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v1]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v1]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f> qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v1]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v1]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f== qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v1]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v1]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v2]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f< qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v2]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v2]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f> qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v2]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v2]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f== qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v2]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v2]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v3]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f< qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v3]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v3]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f> qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v3]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v3]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f== qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v3]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v3]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v4]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f< qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v4]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v4]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f> qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v4]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v4]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f== qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v4]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v4]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v5]
    .if xmm2 f< xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f< qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v5]
    .if xmm2 f<= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f<= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v5]
    .if xmm2 f> xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f> qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v5]
    .if xmm2 f>= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f>= qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v5]
    .if xmm2 f== xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f== qword [v5]
        print "W"
        .break
    .endw
    movsd xmm2, [v5]
    movsd xmm3, [v5]
    .if xmm2 f!= xmm3
        print "1"
    .else
        print "0"
    .endif
    movsd xmm2, [v5]                ; again: print may change xmm registers
    .while xmm2 f!= qword [v5]
        print "W"
        .break
    .endw
    print "\n"
    sys_exit 0
