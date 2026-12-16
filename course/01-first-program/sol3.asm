; sol3.asm - exercise 3: print "bye" and exit with status 7
%include "syscalls.inc"

section .text
global _start

_start:
    print_lit "bye", 10
    sys_exit 7
