; hello.asm - the startup benchmark: print one line, exit
%include "io.inc"
section .text
global _start
_start:
    print_lit "hello", 10
    sys_exit 0
