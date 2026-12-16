; map_stress_test.asm - 200000 random set/delete operations (xorshift64);
; run.sh replays the same sequence on a Python dict and compares
%include "proc.inc"
%include "fmt.inc"
%include "map.inc"
section .bss
m:      resb Map_size
iter:   resq 1
key:    resb 32
state:  resq 1
section .text
global _start
proc rnd                              ; xorshift64
    mov rax, [state]
    mov rdx, rax
    shl rdx, 13
    xor rax, rdx
    mov rdx, rax
    shr rdx, 7
    xor rax, rdx
    mov rdx, rax
    shl rdx, 17
    xor rax, rdx
    mov [state], rax
endproc
_start:
    mov rax, 88172645463325252
    mov [state], rax
    map_init m
    xor r12d, r12d
.op:
    invoke rnd
    mov r13, rax
    mov rax, r13
    xor edx, edx
    mov ecx, 3000
    div rcx
    sprint key, 32, "k%d", rdx
    mov rbx, rax                      ; key length
    mov rax, r13
    shr rax, 32
    and eax, 3
    .if rax == 0
        map_deln m, key, rbx
    .else
        mov r14, r13
        shr r14, 40
        map_setn m, key, rbx, r14
    .endif
    inc r12
    cmp r12, 200000
    jb .op
    mov qword [iter], 0
.dump:
    map_next m, iter
    test rax, rax
    jz .done
    print "%s %d\n", rax, rdx
    jmp .dump
.done:
    sys_exit 0
