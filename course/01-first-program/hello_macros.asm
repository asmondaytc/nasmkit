; hello_macros.asm - the same as hello_raw.asm, with nasmkit macros
%include "syscalls.inc"

section .text
global _start

_start:
    print_lit "Hello from assembly!", 10
    sys_exit 0
