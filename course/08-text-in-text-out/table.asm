; table.asm - lesson 8: building text in memory with sprint, then lining
; it up. Prices are kept in cents (integers) and shown as euros.

%include "proc.inc"
%include "fmt.inc"

section .data
names:  dq apple, bread, coffee
cents:  dq 45, 249, 1099
count   equ 3
apple:  db "apple", 0
bread:  db "bread (large)", 0
coffee: db "coffee", 0

section .bss
money:  resb 32

section .text
global _start

; euros(cents) -> money = "12.34"
proc euros, c
    mov rax, [c]
    xor edx, edx
    mov ecx, 100
    div rcx                     ; rax = euros, rdx = cents
    sprint money, 32, "%d.%02d", rax, rdx
endproc

_start:
    print "%-15s %8s\n", "item", "price"
    print "%-15s %8s\n", "---------------", "--------"
    xor ebx, ebx
    xor r12d, r12d              ; total
    .while rbx < count
        mov rax, [cents + rbx*8]
        add r12, rax
        invoke euros, rax
        print "%-15s %8s\n", qword [names + rbx*8], money
        inc rbx
    .endw
    invoke euros, r12
    print "%-15s %8s\n", "total", money
    sys_exit 0
