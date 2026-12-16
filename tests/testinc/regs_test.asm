; regs_test.asm - a check, passing or failing, keeps every general register,
; the flags and all 16 xmm registers
%include "test.inc"

section .bss
alignb 16
before: resb 16 * 16 + 16 * 8 + 8
after:  resb 16 * 16 + 16 * 8 + 8

section .text
; fill(): known values everywhere (rsp and rbp left alone)
%macro FILL 0
    mov rax, 0x1111
    mov rbx, 0x2222
    mov rcx, 0x3333
    mov rdx, 0x4444
    mov rsi, 0x5555
    mov rdi, 0x6666
    mov r8, 0x8888
    mov r9, 0x9999
    mov r10, 0xaaaa
    mov r11, 0xbbbb
    mov r12, 0xcccc
    mov r13, 0xdddd
    mov r14, 0xeeee
    mov r15, 0xffff
    %assign i 0
    %rep 16
        movq xmm %+ i, r %+ 15
        pinsrw xmm %+ i, eax, 3
        add eax, 1
    %assign i i+1
    %endrep
    mov rax, 0x1111
    cmp rax, 0x2000                     ; flags: CF=1 (below), ZF=0
%endmacro
; SAVE where: every register and the flags into memory
%macro SAVE 1
    pushfq
    pop qword [%1 + 256 + 128]
    %assign i 0
    %rep 16
        movdqu [%1 + i*16], xmm %+ i
    %assign i i+1
    %endrep
    mov [%1 + 256], rax
    mov [%1 + 256 + 8], rbx
    mov [%1 + 256 + 16], rcx
    mov [%1 + 256 + 24], rdx
    mov [%1 + 256 + 32], rsi
    mov [%1 + 256 + 40], rdi
    mov [%1 + 256 + 48], r8
    mov [%1 + 256 + 56], r9
    mov [%1 + 256 + 64], r10
    mov [%1 + 256 + 72], r11
    mov [%1 + 256 + 80], r12
    mov [%1 + 256 + 88], r13
    mov [%1 + 256 + 96], r14
    mov [%1 + 256 + 104], r15
%endmacro

testcase "a passing check keeps everything"
    uses rbx, r12, r13, r14, r15
    FILL
    SAVE before
    FILL
    expect_eq rcx, 0x3333
    SAVE after
    expect_mem before, after, 16 * 16 + 16 * 8 + 8
endtest

testcase "a failing check keeps everything (this test fails on purpose)"
    uses rbx, r12, r13, r14, r15
    FILL
    SAVE before
    FILL
    expect_eq rcx, 1
    SAVE after
    mov rax, [before + 256 + 128]
    and rax, 0xfff
    mov rcx, [after + 256 + 128]
    and rcx, 0xfff
    mov [before + 256 + 128], rax
    mov [after + 256 + 128], rcx
    expect_mem before, after, 16 * 16 + 16 * 8 + 8
endtest
