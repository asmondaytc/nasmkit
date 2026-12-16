; =============================================================================
;  lib/memfind.asm - searching memory with SIMD for str.inc         (nasmkit)
; =============================================================================
;  char *nk_mem_find(hay, len, needle, nlen)         first copy of needle
;  char *nk_mem_find_nocase(hay, len, needle, nlen)  the same, ASCII case
;                                                    ignored (a = A)
;  char *nk_mem_chr(buf, len, byte)                  first byte, or 0
;  char *nk_mem_rchr(buf, len, byte)                 last byte, or 0
;  long  nk_mem_count(buf, len, byte)                how many times
;  AVX2 (32 bytes per step) when the CPU has it, else SSE2 (16): decided on
;  the first call. mem_find compares the needle's first and last byte at
;  32 positions at once and looks closer only where both fit (Wojciech
;  Mula, "SIMD-friendly algorithms for substring searching"). Never reads
;  outside the buffers. System V ABI; rbx, rbp, r12-r15 preserved; the
;  vector registers are not (none are in the System V ABI).
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "simd.inc"

extern nk_cpu_has

section .bss
global nk_mem_vec_mode                 ; tests set 1 to try the SSE2 code
nk_mem_vec_mode:
vec_mode: resb 1                        ; 0 not asked yet, 1 SSE2, 2 AVX2

section .text
global nk_mem_find, nk_mem_find_nocase, nk_mem_chr, nk_mem_rchr, nk_mem_count

; jump to %1 unless the CPU has AVX2 (keeps the argument registers)
%macro IF_NO_AVX2 1
    cmp byte [rel vec_mode], 0
    jne %%known
    call detect
%%known:
    cmp byte [rel vec_mode], 2
    jne %1
%endmacro

; xmm = the byte in a 32-bit register, in all 16 lanes (SSE2)
%macro BCAST16 2
    movd %1, %2
    punpcklbw %1, %1
    pshuflw %1, %1, 0
    pshufd %1, %1, 0
%endmacro
; ymm = the byte in all 32 lanes (AVX2); %1 = register number
%macro BCAST32 2
    vmovd xmm%1, %2
    vpbroadcastb ymm%1, xmm%1
%endmacro

detect:
    push rdi
    push rsi
    push rdx
    push rcx
    push r8
    push r9
    push r10
    push r11
    mov edi, CPU_AVX2
    call nk_cpu_has
    inc eax                             ; 0 -> 1 (SSE2), 1 -> 2 (AVX2)
    mov [rel vec_mode], al
    pop r11
    pop r10
    pop r9
    pop r8
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    ret

; ---- mem_chr --------------------------------------------------------------------
nk_mem_chr:
    IF_NO_AVX2 .sse
    BCAST32 1, edx
.a_loop:
    cmp rsi, 32
    jb .a_tail
    vpcmpeqb ymm0, ymm1, [rdi]
    vpmovmskb eax, ymm0
    test eax, eax
    jnz .a_found
    add rdi, 32
    sub rsi, 32
    jmp .a_loop
.a_found:
    vzeroupper
    bsf eax, eax
    add rax, rdi
    ret
.a_tail:
    vzeroupper
    jmp .tail
.sse:
    BCAST16 xmm1, edx
.s_loop:
    cmp rsi, 16
    jb .tail
    movdqu xmm0, [rdi]
    pcmpeqb xmm0, xmm1
    pmovmskb eax, xmm0
    test eax, eax
    jnz .s_found
    add rdi, 16
    sub rsi, 16
    jmp .s_loop
.s_found:
    bsf eax, eax
    add rax, rdi
    ret
.tail:
    test rsi, rsi
    jz .none
    cmp [rdi], dl
    je .hit
    inc rdi
    dec rsi
    jmp .tail
.hit:
    mov rax, rdi
    ret
.none:
    xor eax, eax
    ret

; ---- mem_rchr: from the end -------------------------------------------------------
nk_mem_rchr:
    IF_NO_AVX2 .sse
    BCAST32 1, edx
.a_loop:
    cmp rsi, 32
    jb .a_tail
    vpcmpeqb ymm0, ymm1, [rdi + rsi - 32]
    vpmovmskb eax, ymm0
    test eax, eax
    jnz .a_found
    sub rsi, 32
    jmp .a_loop
.a_found:
    vzeroupper
    bsr eax, eax
    add rax, rsi
    lea rax, [rdi + rax - 32]
    ret
.a_tail:
    vzeroupper
    jmp .tail
.sse:
    BCAST16 xmm1, edx
.s_loop:
    cmp rsi, 16
    jb .tail
    movdqu xmm0, [rdi + rsi - 16]
    pcmpeqb xmm0, xmm1
    pmovmskb eax, xmm0
    test eax, eax
    jnz .s_found
    sub rsi, 16
    jmp .s_loop
.s_found:
    bsr eax, eax
    add rax, rsi
    lea rax, [rdi + rax - 16]
    ret
.tail:
    test rsi, rsi
    jz .none
    dec rsi
    cmp [rdi + rsi], dl
    jne .tail
    lea rax, [rdi + rsi]
    ret
.none:
    xor eax, eax
    ret

; ---- mem_count ----------------------------------------------------------------------
; AVX2: the compare results (-1 per hit) are added up bytewise for up to
; 255 blocks of 32 bytes, then summed with vpsadbw; 4 blocks per step.
nk_mem_count:
    xor r8d, r8d                        ; the count
    IF_NO_AVX2 .sse
    BCAST32 1, edx
    vpxor xmm7, xmm7, xmm7              ; 64-bit sums
.a_outer:
    cmp rsi, 128
    jb .a_rest
    mov ecx, 63                         ; 63 x 4 = 252 blocks, at most
    vpxor xmm6, xmm6, xmm6              ; byte counters
.a_inner:
    vpcmpeqb ymm0, ymm1, [rdi]
    vpcmpeqb ymm2, ymm1, [rdi + 32]
    vpcmpeqb ymm3, ymm1, [rdi + 64]
    vpcmpeqb ymm4, ymm1, [rdi + 96]
    vpsubb ymm6, ymm6, ymm0
    vpsubb ymm6, ymm6, ymm2
    vpsubb ymm6, ymm6, ymm3
    vpsubb ymm6, ymm6, ymm4
    add rdi, 128
    sub rsi, 128
    cmp rsi, 128
    jb .a_sum
    dec ecx
    jnz .a_inner
.a_sum:
    vpxor xmm0, xmm0, xmm0
    vpsadbw ymm6, ymm6, ymm0
    vpaddq ymm7, ymm7, ymm6
    jmp .a_outer
.a_rest:
    vextracti128 xmm0, ymm7, 1
    vpaddq xmm7, xmm7, xmm0
    vpshufd xmm0, xmm7, 0x4e
    vpaddq xmm7, xmm7, xmm0
    vmovq rax, xmm7
    add r8, rax
.a_32:
    cmp rsi, 32
    jb .a_done
    vpcmpeqb ymm0, ymm1, [rdi]
    vpmovmskb eax, ymm0
    popcnt eax, eax                     ; every AVX2 CPU has popcnt
    add r8, rax
    add rdi, 32
    sub rsi, 32
    jmp .a_32
.a_done:
    vzeroupper
    jmp .tail
.sse:
    BCAST16 xmm1, edx
.s_loop:
    cmp rsi, 16
    jb .tail
    movdqu xmm0, [rdi]
    pcmpeqb xmm0, xmm1
    pmovmskb eax, xmm0
.s_bits:
    test eax, eax
    jz .s_next
    lea ecx, [rax - 1]
    and eax, ecx
    inc r8
    jmp .s_bits
.s_next:
    add rdi, 16
    sub rsi, 16
    jmp .s_loop
.tail:
    test rsi, rsi
    jz .done
    cmp [rdi], dl
    jne .t_next
    inc r8
.t_next:
    inc rdi
    dec rsi
    jmp .tail
.done:
    mov rax, r8
    ret

; ---- mem_find ---------------------------------------------------------------------
; registers in find: r12 = hay, r13 = last position a copy can start at,
; r14 = needle, r15 = its length, rbx = position, ebp = 1 to ignore case
nk_mem_find_nocase:
    mov r8d, 1
    jmp find
nk_mem_find:
    xor r8d, r8d
find:
    test rcx, rcx
    jz .empty
    cmp rcx, rsi
    ja .none
    cmp rcx, 1
    jne .general
    test r8d, r8d
    jnz .general
    movzx edx, byte [rdx]               ; one byte: mem_chr
    jmp nk_mem_chr
.empty:
    mov rax, rdi
    ret
.none:
    xor eax, eax
    ret
.general:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    sub r13, rcx
    mov r14, rdx
    mov r15, rcx
    mov ebp, r8d
    xor ebx, ebx
    ; first byte: r8d, and in the other case r9d; last byte: r10d, r11d
    movzx edi, byte [r14]
    call other_case
    mov r8d, edi
    mov r9d, eax
    movzx edi, byte [r14 + r15 - 1]
    call other_case
    mov r10d, edi
    mov r11d, eax
    test ebp, ebp
    jnz .cases
    mov r9d, r8d                        ; exact: the same byte twice
    mov r11d, r10d
.cases:
    lea rax, [r12 + r15 - 1]            ; r10 (after the broadcasts): where
    push rax                            ; the last bytes are read
    IF_NO_AVX2 .sse
    BCAST32 2, r8d
    BCAST32 3, r9d
    BCAST32 4, r10d
    BCAST32 5, r11d
    pop r10
    test ebp, ebp
    jnz .ai_loop
.a_loop:                                ; exact
    lea rax, [rbx + 31]
    cmp rax, r13
    ja .a_end
    vpcmpeqb ymm0, ymm2, [r12 + rbx]
    vpcmpeqb ymm1, ymm4, [r10 + rbx]
    vpand ymm0, ymm0, ymm1
    vpmovmskb eax, ymm0
    test eax, eax
    jnz .a_cand
    add rbx, 32
    jmp .a_loop
.a_cand:
    mov r9d, eax
.a_bit:
    bsf ecx, r9d
    lea rdi, [rbx + rcx]
    call verify
    je .a_found
    lea eax, [r9 - 1]
    and r9d, eax
    jnz .a_bit
    add rbx, 32
    jmp .a_loop
.ai_loop:                               ; ignoring case
    lea rax, [rbx + 31]
    cmp rax, r13
    ja .a_end
    vmovdqu ymm0, [r12 + rbx]
    vmovdqu ymm1, [r10 + rbx]
    vpcmpeqb ymm6, ymm0, ymm2
    vpcmpeqb ymm0, ymm0, ymm3
    vpor ymm6, ymm6, ymm0
    vpcmpeqb ymm7, ymm1, ymm4
    vpcmpeqb ymm1, ymm1, ymm5
    vpor ymm7, ymm7, ymm1
    vpand ymm6, ymm6, ymm7
    vpmovmskb eax, ymm6
    test eax, eax
    jnz .ai_cand
    add rbx, 32
    jmp .ai_loop
.ai_cand:
    mov r9d, eax
.ai_bit:
    bsf ecx, r9d
    lea rdi, [rbx + rcx]
    call verify
    je .a_found
    lea eax, [r9 - 1]
    and r9d, eax
    jnz .ai_bit
    add rbx, 32
    jmp .ai_loop
.a_found:
    vzeroupper
    jmp .found
.a_end:
    vzeroupper
    jmp .tail
.sse:
    BCAST16 xmm2, r8d
    BCAST16 xmm3, r9d
    BCAST16 xmm4, r10d
    BCAST16 xmm5, r11d
    pop r10
.s_loop:
    lea rax, [rbx + 15]
    cmp rax, r13
    ja .tail
    movdqu xmm0, [r12 + rbx]
    movdqu xmm1, [r10 + rbx]
    movdqa xmm6, xmm0
    pcmpeqb xmm6, xmm2
    pcmpeqb xmm0, xmm3
    por xmm6, xmm0
    movdqa xmm7, xmm1
    pcmpeqb xmm7, xmm4
    pcmpeqb xmm1, xmm5
    por xmm7, xmm1
    pand xmm6, xmm7
    pmovmskb eax, xmm6
    test eax, eax
    jnz .s_cand
    add rbx, 16
    jmp .s_loop
.s_cand:
    mov r9d, eax
.s_bit:
    bsf ecx, r9d
    lea rdi, [rbx + rcx]
    call verify
    je .found
    lea eax, [r9 - 1]
    and r9d, eax
    jnz .s_bit
    add rbx, 16
    jmp .s_loop
.tail:                                  ; the last few positions, one by one
    cmp rbx, r13
    ja .notfound
    mov rdi, rbx
    call verify
    je .found
    inc rbx
    jmp .tail
.notfound:
    xor eax, eax
    jmp .ret
.found:
    lea rax, [r12 + rdi]
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

; verify(rdi = position): ZF = 1 if the needle is there. Uses rax, rcx,
; rdx, rsi; keeps rdi, r8-r11 and the vector registers.
verify:
    lea rsi, [r12 + rdi]
    xor ecx, ecx
    test ebp, ebp
    jnz .fold
.q:
    lea rax, [rcx + 8]
    cmp rax, r15
    ja .b
    mov rax, [rsi + rcx]
    cmp rax, [r14 + rcx]
    jne .ret
    add rcx, 8
    jmp .q
.b:
    cmp rcx, r15
    je .equal
    mov al, [rsi + rcx]
    cmp al, [r14 + rcx]
    jne .ret
    inc rcx
    jmp .b
.fold:
    cmp rcx, r15
    je .equal
    movzx eax, byte [rsi + rcx]
    lea edx, [rax - 'A']
    cmp edx, 25
    ja .f1
    or eax, 32
.f1:
    movzx edx, byte [r14 + rcx]
    push rdx
    sub edx, 'A'
    cmp edx, 25
    pop rdx
    ja .f2
    or edx, 32
.f2:
    cmp eax, edx
    jne .ret
    inc rcx
    jmp .fold
.equal:
    cmp eax, eax                        ; ZF = 1
.ret:
    ret

; other_case(edi = byte) -> eax = the same letter in the other case (the
; byte itself if it is not an ASCII letter); keeps everything but rax, rcx
other_case:
    mov eax, edi
    lea ecx, [rdi - 'a']
    cmp ecx, 25
    jbe .up
    lea ecx, [rdi - 'A']
    cmp ecx, 25
    jbe .down
    ret
.up:
    sub eax, 32
    ret
.down:
    add eax, 32
    ret
