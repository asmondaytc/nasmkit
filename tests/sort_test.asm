; sort_test.asm - vec_sort and vec_sort_unstable against Python
; stdin: lines "MODE N SEED PATTERN ESIZE"
;   MODE    0 vec_sort, 1 vec_sort_unstable, 2 unstable with heapsort only,
;           3 unstable switching to heapsort after 2 levels
;   PATTERN 0 keys in -25..24 (many equal), 1 all equal, 2 ascending,
;           3 descending, 4 any 64-bit value
;   ESIZE   item size (>= 16): key (8 bytes), original index (8), then
;           filler bytes (index * 7 + offset) & 255 that must move with it
; stdout per case: "N n", then "key index ok" per item in the new order
%include "fmt.inc"
%include "vec.inc"
%include "random.inc"
%include "file.inc"
extern nk_sort_max_depth
section .bss
v:  resb Vec_size
rd: resb NkReader_size
section .text
global _start

proc by_key, a, b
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

_start:
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        mov rbx, rax
        parse_udec rbx
        mov r15, rax                    ; mode
        lea rcx, [rdx + 1]
        parse_udec rcx
        mov r12, rax                    ; n
        lea rcx, [rdx + 1]
        parse_udec rcx
        push rdx
        push rdx
        rand_seed rax
        pop rdx
        pop rdx
        lea rcx, [rdx + 1]
        parse_udec rcx
        mov r13, rax                    ; pattern
        lea rcx, [rdx + 1]
        parse_udec rcx
        mov r14, rax                    ; esize
        vec_init v, r14
        xor ebx, ebx
        .while rbx < r12
            vec_add v
            push rax
            push rax
            .if r13 == 0
                rand_range 50
                sub rax, 25
            .elseif r13 == 1
                mov rax, 7
            .elseif r13 == 2
                mov rax, rbx
            .elseif r13 == 3
                mov rax, r12
                sub rax, rbx
            .else
                rand
            .endif
            mov rcx, rax
            pop rax
            pop rax
            mov [rax], rcx
            mov [rax + 8], rbx
            mov rdx, 16                 ; filler
            .while rdx < r14
                imul ecx, ebx, 7
                add ecx, edx
                mov [rax + rdx], cl
                inc rdx
            .endw
            inc rbx
        .endw
        .if r15 == 0
            vec_sort v, by_key
        .else
            mov qword [nk_sort_max_depth], -1
            .if r15 == 2
                mov qword [nk_sort_max_depth], 0
            .elseif r15 == 3
                mov qword [nk_sort_max_depth], 2
            .endif
            vec_sort_unstable v, by_key
            mov qword [nk_sort_max_depth], -1
        .endif
        print "N %d\n", r12
        xor ebx, ebx
        .while rbx < r12
            vec_at v, rbx
            mov r13, rax
            mov r8, [r13 + 8]           ; its original index
            mov r9, 1                   ; filler intact?
            mov rdx, 16
            .while rdx < r14
                imul ecx, r8d, 7
                add ecx, edx
                .if cl != byte [r13 + rdx]
                    xor r9d, r9d
                .endif
                inc rdx
            .endw
            print "%d %d %d\n", qword [r13], qword [r13 + 8], r9
            inc rbx
        .endw
        vec_free v
    .endw
    sys_exit 0
