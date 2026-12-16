; trap_clobber.asm - THE classic mistake: printing changes rax
;   print_lit is a write system call; its result (the number of bytes
;   written) comes back in rax, replacing your value.
%include "io.inc"

section .text
global _start

_start:
    mov rax, 6
    imul rax, rax, 7            ; rax = 42
    print_lit "6 * 7 = "        ; ... and now rax = 8, the bytes written
    print_udec rax              ; WRONG: prints 8
    print_nl

    mov rax, 6
    imul rax, rax, 7
    mov rbx, rax                ; right: keep it where printing cannot reach
    print_lit "6 * 7 = "
    print_udec rbx              ; prints 42
    print_nl
    sys_exit 0
