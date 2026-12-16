; fizzbuzz_raw.asm - decisions with cmp and conditional jumps
%include "io.inc"

section .text
global _start

_start:
    mov rbx, 1
next:
    ; remainder by 15, 3 and 5: div leaves it in rdx
    mov rax, rbx
    xor edx, edx
    mov rcx, 15
    div rcx
    test rdx, rdx           ; rdx == 0 ?
    jz fizzbuzz
    mov rax, rbx
    xor edx, edx
    mov rcx, 3
    div rcx
    test rdx, rdx
    jz fizz
    mov rax, rbx
    xor edx, edx
    mov rcx, 5
    div rcx
    test rdx, rdx
    jz buzz
    print_udec rbx
    jmp after
fizzbuzz:
    print_lit "FizzBuzz"
    jmp after
fizz:
    print_lit "Fizz"
    jmp after
buzz:
    print_lit "Buzz"
after:
    print_nl
    inc rbx
    cmp rbx, 15
    jbe next
    sys_exit 0
