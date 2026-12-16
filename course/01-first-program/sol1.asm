; sol1.asm - exercise 1: two lines with one write
%include "syscalls.inc"

section .text
global _start

_start:
    print_lit "Ada Lovelace", 10, "programmer since 1843", 10
    sys_exit 0
