; memfind_test.asm - mem_find, mem_find_nocase, mem_chr, mem_rchr and
; mem_count against plain byte loops, on random data from a small alphabet
; (so there are many partial and full matches). Every buffer ends right
; before a PROT_NONE page: reading one byte too far crashes the test.
;   memfind_test [sse2] [CASES]    sse2: use the SSE2 code, not AVX2
%include "fmt.inc"
%include "random.inc"
%include "args.inc"
%include "str.inc"

extern nk_mem_vec_mode

%define PAGE 4096
%define HAYMAX (2 * PAGE)

section .data
alpha:  db "aAbB", 10, "c"              ; the bytes used most
section .bss
hayend:  resq 1         ; first byte of the guard page after the haystack
ndlend:  resq 1         ; the same for the needle
hay:     resq 1         ; this case's haystack and needle
ndl:     resq 1
hlen:    resq 1
nlen:    resq 1
wrong:   resq 5         ; mismatches per routine
hits:    resq 1         ; finds that found something (the test is not empty)

section .text
global _start

; random_byte() -> rax: mostly from alpha, sometimes any byte
proc random_byte
    rand_range 8
    .if rax < 6
        movzx eax, byte [alpha + rax]
    .else
        rand
        movzx eax, al
    .endif
endproc

; guarded(pages) -> rax = end of `pages` readable pages, a PROT_NONE page after
proc guarded, pages
    uses rbx
    mov rbx, [pages]
    inc rbx
    shl rbx, 12
    sys_mmap 0, rbx, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    or_die "mmap"
    lea rbx, [rax + rbx - PAGE]
    sys_mprotect rbx, PAGE, PROT_NONE
    or_die "mprotect"
    mov rax, rbx
endproc

; lower(al) -> eax: ASCII letters to lower case
%macro LOWER 1
    lea r11d, [%1 - 'A']
    cmp r11d, 25
    ja %%done
    or %1, 32
%%done:
%endmacro

; ref_find(nocase) -> rax: the first copy, byte by byte
proc ref_find, nocase
    uses rbx, r12
    mov rax, [hay]
    .if qword [nlen] == 0
        return
    .endif
    xor ebx, ebx                        ; position
    mov r12, [hlen]
    sub r12, [nlen]                     ; last start
    .if r12 < 0
        return 0
    .endif
    .while rbx <= r12
        xor ecx, ecx
        .while rcx < qword [nlen]
            mov rsi, [hay]
            add rsi, rbx
            movzx eax, byte [rsi + rcx]
            mov rdi, [ndl]
            movzx edx, byte [rdi + rcx]
            .if qword [nocase] != 0
                LOWER eax
                LOWER edx
            .endif
            .break eax != edx
            inc rcx
        .endw
        .if rcx == qword [nlen]
            mov rax, [hay]
            add rax, rbx
            return
        .endif
        inc rbx
    .endw
    return 0
endproc

; ref_chr(byte, last) -> rax: first (or last) byte, or 0; rdx = count
proc ref_chr, what, last
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    mov rsi, [hay]
    mov r8, [what]
    .while rcx < qword [hlen]
        .if byte [rsi + rcx] == r8b
            inc rdx
            .if rax == 0 || qword [last] != 0
                lea rax, [rsi + rcx]
            .endif
        .endif
        inc rcx
    .endw
endproc

%macro CHECK 2                          ; got (register), slot
    .if %1 != r15
        inc qword [wrong + %2 * 8]
    .endif
%endmacro

_start:
    args_init
    rand_seed 12345
    mov r14, 100000                     ; cases
    mov r12, 1
    .while r12 < qword [nk_argc]
        arg r12
        mov rbx, rax
        str_eq rbx, "sse2"
        .if rax
            mov byte [nk_mem_vec_mode], 1
        .else
            parse_udec rbx
            mov r14, rax
        .endif
        inc r12
    .endw
    invoke guarded, 2
    mov [hayend], rax
    invoke guarded, 1
    mov [ndlend], rax

    xor r13d, r13d
    .while r13 < r14
        ; the haystack: short mostly, sometimes up to 8 KiB
        rand_range 10
        .if rax == 0
            rand_range HAYMAX + 1
        .else
            rand_range 300
        .endif
        mov [hlen], rax
        mov rbx, [hayend]
        sub rbx, rax
        mov [hay], rbx
        xor r12d, r12d
        .while r12 < qword [hlen]
            invoke random_byte
            mov [rbx + r12], al
            inc r12
        .endw
        ; the needle: 0-8 bytes mostly, sometimes up to 70; half the time
        ; copied from the haystack (case flipped at random)
        rand_range 8
        .if rax == 0
            rand_range 71
        .else
            rand_range 9
        .endif
        mov [nlen], rax
        mov rbx, [ndlend]
        sub rbx, rax
        mov [ndl], rbx
        rand_range 2
        mov r15, rax
        mov rax, [nlen]
        .if r15 == 1 && rax <= qword [hlen]
            mov rcx, [hlen]
            sub rcx, rax
            inc rcx
            rand_range rcx
            add rax, [hay]
            mov r15, rax                ; where to copy from
            xor r12d, r12d
            .while r12 < qword [nlen]
                movzx eax, byte [r15 + r12]
                push rax
                push rax
                rand_range 4
                pop rcx
                pop rcx
                .if rax == 0                ; flip a letter's case
                    mov edx, ecx
                    or edx, 32
                    sub edx, 'a'
                    .if edx u<= 25
                        xor ecx, 32
                    .endif
                .endif
                mov [rbx + r12], cl
                inc r12
            .endw
        .else
            xor r12d, r12d
            .while r12 < qword [nlen]
                invoke random_byte
                mov [rbx + r12], al
                inc r12
            .endw
        .endif

        ; mem_find, mem_find_nocase
        invoke ref_find, 0
        mov r15, rax
        .if rax != 0
            inc qword [hits]
        .endif
        mem_find qword [hay], qword [hlen], qword [ndl], qword [nlen]
        CHECK rax, 0
        invoke ref_find, 1
        mov r15, rax
        mem_find_nocase qword [hay], qword [hlen], qword [ndl], qword [nlen]
        CHECK rax, 1
        ; mem_chr, mem_rchr, mem_count: the needle's first byte (or 'a')
        mov ebx, 'a'
        .if qword [nlen] != 0
            mov rax, [ndl]
            movzx ebx, byte [rax]
        .endif
        invoke ref_chr, rbx, 0
        mov r15, rax
        mov r12, rdx
        mem_chr qword [hay], qword [hlen], rbx
        CHECK rax, 2
        invoke ref_chr, rbx, 1
        mov r15, rax
        mem_rchr qword [hay], qword [hlen], rbx
        CHECK rax, 3
        mov r15, r12
        mem_count qword [hay], qword [hlen], rbx
        CHECK rax, 4
        inc r13
    .endw
    ; 16000 bytes, all newlines: the counters per byte must not overflow
    invoke guarded, 4
    lea rbx, [rax - 16000]
    mem_set rbx, 10, 16000
    mem_count rbx, 16000, 10
    .if rax != 16000
        inc qword [wrong + 32]
    .endif
    mem_count rbx, 15999, 10
    .if rax != 15999
        inc qword [wrong + 32]
    .endif
    mov rbx, 1
    .if byte [nk_mem_vec_mode] == 2
        mov rbx, 2
    .endif
    print "%d cases (%s), %d found: wrong find %d, nocase %d, chr %d, rchr %d, count %d\n", r14, qword [names + rbx*8], qword [hits], qword [wrong], qword [wrong+8], qword [wrong+16], qword [wrong+24], qword [wrong+32]
    quit 0

section .data
n_sse2: db "SSE2", 0
n_avx2: db "AVX2", 0
names:  dq 0, n_sse2, n_avx2
