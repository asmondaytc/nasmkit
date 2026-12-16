; sol3_calc.asm - lesson 8, exercise 3: a calculator
; Each line of input is  NUMBER OP NUMBER  (OP is + - * / %); the answer is
; printed, or why the line could not be worked out.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size
line:   resb 256
cursor: resq 1

section .text
global _start

; number(word, len) -> rax = value, rdx = 1 if the word is a number
proc number, w, n
    parse_sdec qword [w]
    mov rcx, [w]
    add rcx, [n]
    .if rdx == rcx && qword [n] > 0
        mov edx, 1
    .else
        xor edx, edx
    .endif
endproc

; calculate() - work out the expression in line[]
proc calculate
    uses rbx, r12, r13, r14
    lea rax, [line]
    mov [cursor], rax
    next_token cursor, " \t"
    .if rax == 0
        return 0                        ; an empty line: nothing to say
    .endif
    invoke number, rax, rdx
    .if rdx == 0
        print "not a number at the start\n"
        return 0
    .endif
    mov r12, rax                        ; left
    next_token cursor, " \t"
    .if rax == 0 || rdx != 1
        print "expected an operator (+ - * / %%)\n"
        return 0
    .endif
    movzx r14d, byte [rax]              ; operator
    next_token cursor, " \t"
    .if rax == 0
        print "expected a second number\n"
        return 0
    .endif
    invoke number, rax, rdx
    .if rdx == 0
        print "the second operand is not a number\n"
        return 0
    .endif
    mov r13, rax                        ; right
    next_token cursor, " \t"
    .if rax != 0
        print "too much on the line\n"
        return 0
    .endif
    .if r14 == '+'
        lea rax, [r12 + r13]
    .elseif r14 == '-'
        mov rax, r12
        sub rax, r13
    .elseif r14 == '*'
        mov rax, r12
        imul rax, r13
    .elseif r14 == '/' || r14 == '%'
        .if r13 == 0
            print "division by zero\n"
            return 0
        .endif
        mov rax, r12
        cqo                             ; sign-extend into rdx for idiv
        idiv r13                        ; rax = quotient, rdx = remainder
        .if r14 == '%'
            mov rax, rdx
        .endif
    .else
        print "unknown operator '%c'\n", r14
        return 0
    .endif
    print "%d %c %d = %d\n", r12, r14, r13, rax
endproc

_start:
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        invoke calculate
    .endw
    sys_exit 0
