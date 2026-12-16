; {{NAME}}.asm - pure system calls, no libc (linked with ld)

%include "io.inc"

section .data

section .bss

section .text
global _start

_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv  (argv[i] = [r13 + i*8])

    print_lit "Hello from {{NAME}}", 10

    sys_exit 0
