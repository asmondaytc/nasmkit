; {{NAME}}.asm - uses the C library (linked with gcc)

%include "ccall.inc"
%include "io.inc"

extern printf, puts

section .rodata
cstr greeting, "Hello from {{NAME}}, argc = %d", 10

section .text
global main

; int main(int argc, char **argv)   argc in edi, argv in rsi
cfunc main
    mov r12d, edi               ; argc
    mov r13, rsi                ; argv
    ccall printf, greeting, r12
    xor eax, eax                ; return 0
cret
