; sol5.asm - exercise 5: bubble sort an array of 8 numbers
%include "proc.inc"
%include "fmt.inc"

section .data
numbers: dq 42, -7, 15, 0, 99, -30, 8, 15
COUNT    equ ($ - numbers) / 8

section .text
global _start

_start:
    mov rbx, COUNT - 1                  ; passes left
    .while rbx u> 0
        xor ecx, ecx
        .while rcx u< rbx
            mov rax, [numbers + rcx*8]
            mov rdx, [numbers + rcx*8 + 8]
            .if rax > rdx               ; signed: out of order, swap
                mov [numbers + rcx*8], rdx
                mov [numbers + rcx*8 + 8], rax
            .endif
            inc rcx
        .endw
        dec rbx
    .endw
    xor ebx, ebx
    .while rbx u< COUNT
        print "%d ", qword [numbers + rbx*8]
        inc rbx
    .endw
    print_nl
    sys_exit 0
