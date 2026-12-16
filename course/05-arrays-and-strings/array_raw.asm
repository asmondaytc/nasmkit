; array_raw.asm - sum, smallest and largest of an array, by hand
%include "fmt.inc"

section .data
numbers: dq 12, -5, 33, 7, 0, -19, 21, 8
COUNT    equ ($ - numbers) / 8          ; 8 bytes per number

section .text
global _start

_start:
    xor ebx, ebx                ; sum
    mov r12, [numbers]          ; smallest so far = first element
    mov r13, r12                ; largest so far
    xor ecx, ecx                ; index i
loop_top:
    mov rax, [numbers + rcx*8]  ; element i: base + index * 8
    add rbx, rax
    cmp rax, r12
    jge not_smaller             ; signed compare: jge, jl ...
    mov r12, rax
not_smaller:
    cmp rax, r13
    jle not_larger
    mov r13, rax
not_larger:
    inc rcx
    cmp rcx, COUNT
    jb loop_top
    print "sum %d, smallest %d, largest %d\n", rbx, r12, r13
    sys_exit 0
