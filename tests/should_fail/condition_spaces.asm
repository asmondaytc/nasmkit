; must NOT assemble: operators need spaces (rax > 5)
%include "proc.inc"
section .text
global _start
_start:
    .if rax>5
    .endif
