; a proc argument named like an operand size must be refused
%include "proc.inc"
section .text
proc first_byte, byte
    movzx eax, byte [rdi]
endproc
