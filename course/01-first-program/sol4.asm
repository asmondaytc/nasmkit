; sol4.asm - exercise 4: print only the middle word of a longer string
;   write takes an address and a count, so any slice of memory can be written
section .rodata
text: db "one two three", 10

section .text
global _start

_start:
    mov rax, 1
    mov rdi, 1
    mov rsi, text + 4   ; start at "two"
    mov rdx, 3          ; three bytes
    syscall
    mov rax, 1
    mov rdi, 1
    mov rsi, text + 13  ; the newline at the end
    mov rdx, 1
    syscall
    mov rax, 60
    xor edi, edi        ; status 0 (xor of a register with itself = 0)
    syscall
