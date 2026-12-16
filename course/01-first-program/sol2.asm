; sol2.asm - exercise 2: a message on stderr (file descriptor 2), raw
section .rodata
err:     db "something went wrong", 10
err_len  equ $ - err

section .text
global _start

_start:
    mov rax, 1          ; write
    mov rdi, 2          ; fd 2 = stderr
    mov rsi, err
    mov rdx, err_len
    syscall
    mov rax, 60
    mov rdi, 1          ; a failure status
    syscall
