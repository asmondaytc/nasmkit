; proc_c_test.asm - a proc is a C-ABI function: libc's qsort calls it back
%include "proc.inc"
%include "io.inc"

extern qsort

section .data
nums:   dq 42, -7, 1000, 0, 13, -7, 5
NNUMS   equ ($ - nums) / 8

section .text
global main

; int compare(const long *x, const long *y)  -  for qsort
proc compare, x, y
    mov rax, [x]
    mov rax, [rax]              ; *x
    mov rdx, [y]
    mov rdx, [rdx]              ; *y
    .if rax < rdx
        return -1
    .elseif rax > rdx
        return 1
    .endif
    return 0
endproc

proc main
    uses rbx
    invoke qsort, nums, NNUMS, 8, compare
    xor ebx, ebx
    .while rbx u< NNUMS
        print_sdec qword [nums + rbx*8]
        print_lit " "
        inc rbx
    .endw
    print_nl
    return 0
endproc
