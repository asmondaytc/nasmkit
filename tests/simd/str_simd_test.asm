; str_simd_test.asm - drive the SSE2 string routines with cases from a file
; Usage: str_simd_test CASES   (written by tests/simd/str_simd_model.py)
;
; Each case: a 16-byte header, then NA bytes of A, then NB bytes of B.
;   op u8 ('L' strlen, 'C' str_chr, 'E' mem_eq), c u8, atend u8, fill u8,
;   offa u16, offb u16, na u32, nb u32
; A and B are copied into two separate 64 KiB regions, each followed by a
; PROT_NONE guard page. atend = 1 puts the last byte right before the guard
; (so any read past the end would crash); otherwise at offset offa / offb.
; The 16 bytes before A are filled with `fill` (0 or c: bytes that the
; routine reads in its first aligned block but must ignore).
; Output, one line per case: L -> length, C -> offset or -1, E -> 1 / 0.
; Last line: whether rbx..r15, rcx/rdx (strlen) and xmm0-xmm15 survived.
%include "str.inc"
%include "fmt.inc"
%include "file.inc"
%include "args.inc"

REGION equ 65536
PAGE   equ 4096

section .bss
ra:     resq 1                          ; region for A
rb:     resq 1                          ; region for B
xsave:  resb 16*16
xafter: resb 16*16

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jnz .have
    fail "usage: str_simd_test CASES"
.have:
    read_file rax
    or_die "cannot read the cases"
    mov r12, rax                        ; r12 = cursor
    lea r13, [rax + rdx]                ; r13 = end
    sys_mmap 0, REGION + PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    mov [ra], rax
    lea rdi, [rax + REGION]
    sys_mprotect rdi, PAGE, PROT_NONE
    sys_mmap 0, REGION + PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    mov [rb], rax
    lea rdi, [rax + REGION]
    sys_mprotect rdi, PAGE, PROT_NONE

.case:
    cmp r12, r13
    jae .regs
    ; where A goes: r14
    mov r14, [ra]
    mov eax, [r12 + 8]                  ; na
    .if byte [r12 + 2] == 1
        add r14, REGION
        sub r14, rax
    .else
        movzx ecx, word [r12 + 4]
        add r14, rcx
    .endif
    ; where B goes: r15
    mov r15, [rb]
    mov eax, [r12 + 12]                 ; nb
    .if byte [r12 + 2] == 1
        add r15, REGION
        sub r15, rax
    .else
        movzx ecx, word [r12 + 6]
        add r15, rcx
    .endif
    ; fill the 16 bytes before A (those inside the region)
    lea rbx, [r14 - 16]
    .while rbx < r14
        .if rbx >= qword [ra]
            mov al, [r12 + 3]
            mov [rbx], al
        .endif
        inc rbx
    .endw
    mov ebx, [r12 + 8]                  ; copy A
    lea rsi, [r12 + 16]
    mem_copy r14, rsi, rbx
    mov eax, [r12 + 8]
    lea rsi, [r12 + 16 + rax]           ; copy B
    mov ebx, [r12 + 12]
    mem_copy r15, rsi, rbx

    movzx eax, byte [r12]
    .if eax == 'L'
        strlen r14
        print "%d\n", rax
    .elseif eax == 'C'
        movzx ebx, byte [r12 + 1]
        str_chr r14, rbx
        .if rax == 0
            print "-1\n"
        .else
            sub rax, r14
            print "%d\n", rax
        .endif
    .else
        mov ebx, [r12 + 8]
        mem_eq r14, r15, rbx
        print "%d\n", rax
    .endif
    mov eax, [r12 + 8]
    mov ecx, [r12 + 12]
    lea r12, [r12 + 16 + rax]
    add r12, rcx
    jmp .case

.regs:
    ; give every xmm register a pattern, call the routines, compare
    xor ecx, ecx
    .while ecx < 256
        lea eax, [ecx + 0x41]
        mov [xsave + rcx], al
        inc ecx
    .endw
%assign i 0
%rep 16
    movdqu xmm %+ i, [xsave + i*16]
%assign i i+1
%endrep
    mov rbx, 0x1111
    mov rcx, 0x2222                     ; nk_strlen promises: only rax changes
    mov rdx, 0x3333
    mov rdi, [ra]
    call nk_strlen
    mov r14, rcx                        ; nklint: ok (checking that it kept them)
    mov r15, rdx                        ; nklint: ok
    str_chr [ra], 'x'
    mov rdi, [ra]
    mov rsi, [rb]
    mov edx, 100
    call nk_mem_eq
    mov rdi, [ra]
    mov rsi, [rb]
    mov edx, 5
    call nk_mem_eq
%assign i 0
%rep 16
    movdqu [xafter + i*16], xmm %+ i
%assign i i+1
%endrep
    .if r14 != 0x2222 || r15 != 0x3333 || rbx != 0x1111
        print "strlen changed rcx/rdx/rbx\n"
        sys_exit 1
    .endif
    mem_eq xsave, xafter, 256
    .if rax == 1
        print "registers kept\n"
    .else
        print "xmm registers changed\n"
    .endif
    sys_exit 0
