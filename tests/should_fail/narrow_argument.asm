; must NOT assemble: 16-bit argument would corrupt the stack (push 2, pop 8)
%include "io.inc"
section .text
global _start
_start:
    print_udec ax
    sys_exit 0
