; sol2_rpn.asm - lesson 9, exercise 2: a reverse Polish calculator
; Each line is numbers and operators: "3 4 + 2 *" is (3 + 4) * 2. Numbers
; go on a stack (a vec); an operator takes the top two and pushes the result.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"
%include "vec.inc"

section .bss
rd:     resb NkReader_size
stack:  resb Vec_size
line:   resb 256
cursor: resq 1

section .text
global _start

; pop2() -> rax = second from the top, rdx = top; rcx = 0 if there were
; fewer than two numbers
proc pop2
    uses rbx
    .if qword [stack + Vec.len] u< 2
        xor ecx, ecx
        return 0
    .endif
    vec_pop stack
    mov rbx, [rax]                      ; top
    vec_pop stack
    mov rax, [rax]
    mov rdx, rbx
    mov ecx, 1
endproc

; evaluate() - the expression in line[]; prints the result or a problem
proc evaluate
    uses rbx, r12, r13
    vec_clear stack
    lea rax, [line]
    mov [cursor], rax
    .while 1
        next_token cursor, " \t"
        .if rax == 0
            .break
        .endif
        mov r12, rax
        mov r13, rdx
        parse_sdec r12
        lea rcx, [r12 + r13]
        .if rdx == rcx                  ; a number: push it
            vec_push stack, rax
            .continue
        .endif
        .if r13 != 1
            print "unknown word '%S'\n", r12, r13
            return 0
        .endif
        movzx ebx, byte [r12]           ; operator
        .if rbx != '+' && rbx != '-' && rbx != '*' && rbx != '/'
            print "unknown word '%S'\n", r12, r13
            return 0
        .endif
        invoke pop2
        .if rcx == 0                    ; nklint: ok (pop2's own rule: rcx = ok flag)
            print "'%c' needs two numbers\n", rbx
            return 0
        .endif
        .if rbx == '+'
            add rax, rdx
        .elseif rbx == '-'
            sub rax, rdx
        .elseif rbx == '*'
            imul rax, rdx
        .elseif rbx == '/'
            .if rdx == 0
                print "division by zero\n"
                return 0
            .endif
            mov rcx, rdx
            cqo
            idiv rcx
        .endif
        vec_push stack, rax
    .endw
    mov rax, [stack + Vec.len]
    .if rax == 0
        return 0                        ; empty line
    .elseif rax != 1
        print "%d numbers left over: missing operators\n", rax
        return 0
    .endif
    vec_at stack, 0
    print "%d\n", qword [rax]
endproc

_start:
    vec_init stack, 8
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
        invoke evaluate
    .endw
    sys_exit 0
