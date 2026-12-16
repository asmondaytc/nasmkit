; sol1.asm - exercise 1: count the vowels in a string
%include "proc.inc"
%include "fmt.inc"

section .rodata
text: db "The quick brown fox jumps over the lazy dog", 0

section .text
global _start

_start:
    lea rsi, [text]
    xor ebx, ebx                    ; vowels
    .while byte [rsi] != 0
        movzx eax, byte [rsi]
        or al, 0x20                 ; lower case (for letters)
        .if al == 'a' || al == 'e' || al == 'i' || al == 'o' || al == 'u'
            inc rbx
        .endif
        inc rsi
    .endw
    print "%d vowels\n", rbx
    sys_exit 0
