; cstr_scope_test.asm - cstr between a label and its .local labels must not
; break the local-label scope (cstr defines its name with equ)
%include "io.inc"
section .text
global _start
_start:
    mov r12, 3
.loop:
    cstr msg, "tick"
    print_cstr msg
    print_nl
    dec r12
    jnz .loop
    sys_exit 0
