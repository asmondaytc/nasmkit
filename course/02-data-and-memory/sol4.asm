; sol4.asm - exercise 4: days in a month from a byte table
%include "io.inc"

section .rodata
;              Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec
month_days: db  31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

section .text
global _start

_start:
    mov rbx, 2                          ; month number, 1 = January
    movzx r12d, byte [month_days + rbx - 1]     ; (r12: print keeps it)
    print_lit "month 2 has "
    print_udec r12
    print_lit " days", 10
    mov rbx, 9
    movzx r12d, byte [month_days + rbx - 1]
    print_lit "month 9 has "
    print_udec r12
    print_lit " days", 10
    sys_exit 0
