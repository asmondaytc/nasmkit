; exit_status.asm - a program that prints nothing and exits with status 42
;   try:  ./build/exit_status; echo $?

section .text
global _start

_start:
    mov rax, 60         ; exit
    mov rdi, 42         ; the status the shell will see in $?
    syscall
