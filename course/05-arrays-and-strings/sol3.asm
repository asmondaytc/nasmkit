; sol3.asm - exercise 3: is it a palindrome?
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

; is_palindrome(str) -> rax = 1 or 0
proc is_palindrome, str
    strlen qword [str]
    mov rsi, [str]
    lea rdi, [rsi + rax - 1]
    .while rsi u< rdi
        mov al, [rsi]
        .if al != [rdi]
            return 0
        .endif
        inc rsi
        dec rdi
    .endw
    return 1
endproc

%macro check 1
    invoke is_palindrome, %1
    print "%-10s %d\n", %1, rax
%endmacro

_start:
    check "level"
    check "rotor"
    check "nasm"
    check "a"
    sys_exit 0
