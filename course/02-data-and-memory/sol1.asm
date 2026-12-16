; sol1.asm - exercise 1: print a string's length worked out by NASM
%include "io.inc"

section .rodata
text:     db "assembly language"
text_len  equ $ - text                  ; computed when assembling

section .text
global _start

_start:
    print_lit "length: "
    print_udec text_len
    print_nl
    sys_exit 0
