; hello_raw.asm - the smallest useful program: no macros at all
;   two system calls: write(1, msg, len) and exit(0)

section .rodata
msg:     db "Hello from assembly!", 10     ; 10 = newline
msg_len  equ $ - msg                        ; length, worked out by NASM

section .text
global _start                               ; where the program starts

_start:
    mov rax, 1          ; system call number 1 = write
    mov rdi, 1          ; argument 1: file descriptor 1 = stdout
    mov rsi, msg        ; argument 2: address of the bytes
    mov rdx, msg_len    ; argument 3: how many bytes
    syscall             ; ask Linux to do it

    mov rax, 60         ; system call number 60 = exit
    mov rdi, 0          ; argument 1: exit status 0 = success
    syscall             ; the program ends here
