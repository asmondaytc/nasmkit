; sol2_sumargs.asm - lesson 8, exercise 2: add the numbers given as arguments
; Words that are not whole numbers are named on stderr and skipped.

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .text
global _start

_start:
    args_init
    xor r12d, r12d              ; sum
    xor r13d, r13d              ; how many were numbers
    mov rbx, 1
    .while rbx u< [nk_argc]
        arg rbx
        mov r14, rax
        parse_sdec r14
        mov r15, rax
        .if rdx != r14 && byte [rdx] == 0   ; digits, and nothing after them
            add r12, r15
            inc r13
        .else
            eprint "skipping '%s': not a number\n", r14
        .endif
        inc rbx
    .endw
    print "%d numbers, sum %d\n", r13, r12
    sys_exit 0
