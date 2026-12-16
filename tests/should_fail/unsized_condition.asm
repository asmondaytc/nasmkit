; must NOT assemble: memory on the left of a condition needs a size
%include "proc.inc"
section .bss
x: resq 1
section .text
global _start
_start:
    .if [x] > 5
    .endif
