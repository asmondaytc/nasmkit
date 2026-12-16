; vecsort_test.asm - vec_sort against Python's sorted() (also stable):
; reads "N SEED" lines on stdin; for each, sorts N 8-byte numbers and N
; 24-byte records (key, original index, filler) with many equal keys
%include "fmt.inc"
%include "vec.inc"
%include "random.inc"
%include "file.inc"
section .bss
nums: resb Vec_size
recs: resb Vec_size
rd:   resb NkReader_size
section .text
global _start

proc cmp_num, a, b                      ; signed 64-bit numbers
    mov rax, [a]
    mov rcx, [b]
    mov rax, [rax]
    mov rcx, [rcx]
    .if rax < rcx
        return -1
    .elseif rax > rcx
        return 1
    .endif
    return 0
endproc

proc cmp_key, a, b                      ; records by key only
    mov rax, [a]
    mov rcx, [b]
    mov rax, [rax]
    sub rax, [rcx]                      ; keys are small: no overflow
endproc

_start:
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        parse_udec rax
        mov r12, rax                    ; N
        inc rdx
        parse_udec rdx
        rand_seed rax
        vec_init nums, 8
        vec_init recs, 24
        xor ebx, ebx
        .while rbx < r12
            rand
            vec_push nums, rax
            vec_add recs
            mov r13, rax
            rand_range 50
            sub rax, 25
            mov [r13], rax              ; key: -25 .. 24, many repeats
            mov [r13 + 8], rbx          ; original position
            inc rbx
        .endw
        xor r15d, r15d                  ; sum of the numbers before sorting
        xor ebx, ebx
        .while rbx < r12
            vec_at nums, rbx
            add r15, [rax]
            inc rbx
        .endw
        vec_sort nums, cmp_num
        vec_sort recs, cmp_key
        print "N %d %u\n", r12, r15
        xor ebx, ebx
        .while rbx < r12
            vec_at nums, rbx
            mov r14, [rax]
            vec_at recs, rbx
            print "%d %d %d\n", r14, qword [rax], qword [rax + 8]
            inc rbx
        .endw
        vec_free nums
        vec_free recs
    .endw
    sys_exit 0
