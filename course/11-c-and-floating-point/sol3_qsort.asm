; sol3_qsort.asm - lesson 11, exercise 3: sort doubles with libc's qsort
; qsort calls back into our proc to compare two elements: a proc follows
; the C calling convention, so C can call it.

%include "proc.inc"
%include "fmt.inc"

extern qsort

section .data
values: dq 3.5, -1.25, 100.0, 0.0, 2.75, -40.5, 3.25, 1e-3
count   equ ($ - values) / 8

section .text
global main

; int compare(const double *a, const double *b): -1, 0 or 1
proc compare, pa, pb
    mov rax, [pa]
    movsd xmm0, [rax]
    mov rax, [pb]
    movsd xmm1, [rax]
    .if xmm0 f< xmm1
        return -1
    .elseif xmm0 f> xmm1
        return 1
    .endif
    return 0
endproc

proc show
    uses rbx
    xor ebx, ebx
    .while rbx < count
        print " %.3f", qword [values + rbx*8]
        inc rbx
    .endw
    print "\n"
endproc

proc main
    print "before:"
    invoke show
    invoke qsort, values, count, 8, compare
    print "after: "
    invoke show
    return 0
endproc
