; count_raw.asm - a loop written by hand: count from 1 to 5
%include "io.inc"

section .text
global _start

_start:
    mov rbx, 1              ; the counter (rbx survives print calls)
again:
    print_udec rbx
    print_nl
    inc rbx                 ; rbx = rbx + 1
    cmp rbx, 5              ; compare: sets the flags as rbx - 5 would
    jbe again               ; jump if below or equal (unsigned <=)
    print_lit "done", 10
    sys_exit 0
