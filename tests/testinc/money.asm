; money.asm - a program that uses the C library (tested by money_test.asm)
;   money CENTS     prints the amount as dollars: 1234 -> $12.34
%include "ccall.inc"
%include "proc.inc"

extern printf, snprintf, atol

section .bss
text: resb 32

section .text
global main

; dollars(cents, buf) -> rax = buf, "$D.CC" (snprintf from the C library)
proc dollars, cents, buf
    uses rbx
    mov rax, [cents]
    xor edx, edx
    mov ecx, 100
    div rcx                             ; rax = dollars, rdx = cents
    mov rbx, rdx
    ccall snprintf, qword [buf], 32, "$%ld.%02ld", rax, rbx
    mov rax, [buf]
endproc

main:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rsi                        ; argv
    ccall atol, qword [rbx + 8]
    invoke dollars, rax, text
    ccall printf, `%s\n`, text
    xor eax, eax
    add rsp, 8
    pop r12
    pop rbx
    ret
