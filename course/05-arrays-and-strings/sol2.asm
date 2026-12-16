; sol2.asm - exercise 2: where is the largest number?
%include "proc.inc"
%include "fmt.inc"

section .data
numbers: dq 4, 81, -3, 99, 17, 99, 2
COUNT    equ ($ - numbers) / 8

section .text
global _start

_start:
    xor ebx, ebx                    ; index of the largest so far
    mov rcx, 1
    .while rcx u< COUNT
        mov rax, [numbers + rcx*8]
        .if rax > [numbers + rbx*8] ; strictly larger: the first 99 wins
            mov rbx, rcx
        .endif
        inc rcx
    .endw
    print "largest is %d at index %d\n", qword [numbers + rbx*8], rbx
    sys_exit 0
