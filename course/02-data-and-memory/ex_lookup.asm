; ex_lookup.asm - a table of pointers: the address of entry i is table + i*8
%include "io.inc"

section .rodata
mon: db "Monday", 0
tue: db "Tuesday", 0
wed: db "Wednesday", 0
thu: db "Thursday", 0
days: dq mon, tue, wed, thu             ; four 8-byte addresses

section .text
global _start

_start:
    mov rbx, 2                          ; which day (counting from 0)
    mov rax, [days + rbx*8]             ; load the pointer stored there
    print_cstr rax
    print_nl
    print_lit "the table starts at "
    print_hex days
    print_lit ", entry 2 is at "
    lea rax, [days + 2*8]               ; lea: the address, not the contents
    print_hex rax
    print_nl
    sys_exit 0
