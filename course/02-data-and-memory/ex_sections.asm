; ex_sections.asm - the three kinds of data, and changing memory
%include "syscalls.inc"

section .rodata                 ; read-only: constant text
title:      db "sections", 10
title_len   equ $ - title

section .data                   ; initialised and writable
greeting:   db "Hello, world", 10
greet_len   equ $ - greeting

section .bss                    ; zero-filled, writable, takes no file space
buffer:     resb 64

section .text
global _start

_start:
    sys_write STDOUT, title, title_len
    sys_write STDOUT, greeting, greet_len
    mov byte [greeting], 'J'            ; change the first byte in memory
    sys_write STDOUT, greeting, greet_len
    ; copy 5 bytes into the empty buffer, then print them
    mov al, [greeting]
    mov [buffer], al
    mov eax, [greeting + 1]             ; 4 bytes at once
    mov [buffer + 1], eax
    mov byte [buffer + 5], 10
    sys_write STDOUT, buffer, 6
    sys_exit 0
