; reverse.asm - reverse a string in place: swap from both ends inward
%include "fmt.inc"

section .data
text: db "stressed", 0              ; .data: writable

section .text
global _start

_start:
    strlen text
    lea rsi, [text]                 ; left end
    lea rdi, [text + rax - 1]       ; right end
.swap:
    cmp rsi, rdi
    jae .done                       ; the ends met
    mov al, [rsi]
    mov dl, [rdi]
    mov [rsi], dl
    mov [rdi], al
    inc rsi
    dec rdi
    jmp .swap
.done:
    print "%s\n", text
    sys_exit 0
