; =============================================================================
;  lib/hash.asm - xxHash64 and SHA-256 for hash.inc                  (nasmkit)
; =============================================================================
;  u64  nk_xxh64(buf, len, seed)              one shot
;  void nk_xxh64_init(state, seed)
;  void nk_xxh64_update(state, buf, len)
;  u64  nk_xxh64_final(state)                 state is not changed
;  void nk_sha256(buf, len, out)              one shot, 32 bytes at out
;  void nk_sha256_init(ctx)
;  void nk_sha256_update(ctx, buf, len)
;  void nk_sha256_final(ctx, out)
;  long nk_sha256_impl(mode)                  SHA_AUTO/PLAIN/SHANI -> in use
;  char *nk_hex_encode(dst, src, len)
;  long nk_xxh64_fd(fd, limit)                rax = 0/-errno, rdx = hash
;  long nk_xxh64_file(path, limit)            the same, opens and closes path
;  long nk_sha256_fd(fd, out)                 rax = 0/-errno
;  long nk_sha256_file(path, out)
;
;  xxHash64: Yann Collet's XXH64 (github.com/Cyan4973/xxHash, doc/
;  xxhash_spec.md), little-endian input. Four 64-bit lanes eat 32-byte
;  stripes; the loop is bound by the two multiplies per 8 bytes.
;  SHA-256: FIPS 180-4. Blocks go through [sha_blocks]: the SHA-NI routine
;  (sha256rnds2 / sha256msg1 / sha256msg2, two rounds per instruction) or
;  the plain one (8 rounds per loop, names rotated by the assembler). The
;  first block picks one (nk_sha256_impl with SHA_AUTO).
;  System V ABI; rbx, rbp, r12-r15 preserved; DF stays clear. No libc.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "simd.inc"
%include "hash.inc"

default rel

extern nk_cpu_has, nk_getenv

%define P1 0x9E3779B185EBCA87
%define P2 0xC2B2AE3D27D4EB4F
%define P3 0x165667B19E3779F9
%define P4 0x85EBCA77C2B2AE63
%define P5 0x27D4EB2F165667C5

%define BUFSZ 65536                     ; read size of the file routines

section .data
align 8
sha_blocks: dq sha_blocks_select        ; block routine in use

section .rodata
align 16
sha_iv:     dd 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
            dd 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
sha_k:      dd 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5
            dd 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
            dd 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3
            dd 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
            dd 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc
            dd 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
            dd 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7
            dd 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
            dd 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13
            dd 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
            dd 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3
            dd 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
            dd 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5
            dd 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
            dd 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208
            dd 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
sha_bswap:  dq 0x0405060700010203, 0x0c0d0e0f08090a0b  ; pshufb: bswap dwords
hexdig:     db "0123456789abcdef"
env_noni:   db "NK_NO_SHANI", 0

section .text
global nk_xxh64, nk_xxh64_init, nk_xxh64_update, nk_xxh64_final
global nk_sha256, nk_sha256_init, nk_sha256_update, nk_sha256_final
global nk_sha256_impl, nk_hex_encode
global nk_xxh64_fd, nk_xxh64_file, nk_sha256_fd, nk_sha256_file

; =============================================================================
;  xxHash64
; =============================================================================

; xxh_stripes - lanes r8..r11 eat rcx (> 0) 32-byte stripes at rsi.
;   rsi ends after them. Clobbers rax, rcx, rdx, rdi.
xxh_stripes:
    mov rdi, P1
    mov rdx, P2
    test rcx, 1
    jz .two
    call .one                           ; odd count: one alone first
    dec rcx
    jz .ret
.two:                                   ; two stripes per loop
%macro XXH_ROUND 2                      ; lane, offset
    mov rax, [rsi + %2]
    imul rax, rdx
    add %1, rax
    rol %1, 31
    imul %1, rdi
%endmacro
    XXH_ROUND r8, 0
    XXH_ROUND r9, 8
    XXH_ROUND r10, 16
    XXH_ROUND r11, 24
    XXH_ROUND r8, 32
    XXH_ROUND r9, 40
    XXH_ROUND r10, 48
    XXH_ROUND r11, 56
    add rsi, 64
    sub rcx, 2
    jnz .two
.ret:
    ret
.one:
    XXH_ROUND r8, 0
    XXH_ROUND r9, 8
    XXH_ROUND r10, 16
    XXH_ROUND r11, 24
    add rsi, 32
    ret

; xxh_converge - rax = the lanes r8..r11 folded into one value (before the
;   length is added). Clobbers rcx, rdx, rdi, r8-r11.
xxh_converge:
    mov rax, r8
    rol rax, 1
    mov rdx, r9
    rol rdx, 7
    add rax, rdx
    mov rdx, r10
    rol rdx, 12
    add rax, rdx
    mov rdx, r11
    rol rdx, 18
    add rax, rdx
    mov rdi, P1
    mov rcx, P2
%macro XXH_MERGE 1
    imul %1, rcx
    rol %1, 31
    imul %1, rdi
    xor rax, %1
    imul rax, rdi
    mov rdx, P4
    add rax, rdx
%endmacro
    XXH_MERGE r8
    XXH_MERGE r9
    XXH_MERGE r10
    XXH_MERGE r11
    ret

; xxh_tail - rax = h (length already added), rsi = the last rcx (< 32)
;   bytes; returns rax = the final hash. Clobbers rcx, rdx, rsi, rdi, r8-r11.
xxh_tail:
    mov rdi, P1
    mov r8, P2
    mov r9, P3
    mov r10, P4
    mov r11, P5
.l8:
    cmp rcx, 8
    jb .l4
    mov rdx, [rsi]
    imul rdx, r8
    rol rdx, 31
    imul rdx, rdi
    xor rax, rdx
    rol rax, 27
    imul rax, rdi
    add rax, r10
    add rsi, 8
    sub rcx, 8
    jmp .l8
.l4:
    cmp rcx, 4
    jb .l1
    mov edx, [rsi]
    imul rdx, rdi
    xor rax, rdx
    rol rax, 23
    imul rax, r8
    add rax, r9
    add rsi, 4
    sub rcx, 4
.l1:
    test rcx, rcx
    jz .avalanche
    movzx edx, byte [rsi]
    imul rdx, r11
    xor rax, rdx
    rol rax, 11
    imul rax, rdi
    inc rsi
    dec rcx
    jmp .l1
.avalanche:
    mov rdx, rax
    shr rdx, 33
    xor rax, rdx
    imul rax, r8
    mov rdx, rax
    shr rdx, 29
    xor rax, rdx
    imul rax, r9
    mov rdx, rax
    shr rdx, 32
    xor rax, rdx
    ret

; xxh_lanes - r8..r11 = the starting lanes for the seed in rdx
xxh_lanes:
    mov rax, P1
    mov r9, P2
    lea r8, [rdx + rax]
    add r8, r9
    add r9, rdx
    mov r10, rdx
    mov r11, rdx
    sub r11, rax
    ret

; nk_xxh64(buf, len, seed) -> rax
nk_xxh64:
    push rbx
    mov rbx, rsi                        ; length
    mov rsi, rdi                        ; cursor
    cmp rbx, 32
    jb .short
    call xxh_lanes
    mov rcx, rbx
    shr rcx, 5
    call xxh_stripes
    call xxh_converge
    jmp .tail
.short:
    mov rax, P5
    add rax, rdx
.tail:
    add rax, rbx
    mov ecx, ebx
    and ecx, 31
    call xxh_tail
    pop rbx
    ret

; nk_xxh64_init(state, seed)
nk_xxh64_init:
    xor eax, eax
    mov [rdi + Xxh64.total], rax
    mov [rdi + Xxh64.memlen], rax
    mov [rdi + Xxh64.seed], rsi
    mov rdx, rsi
    call xxh_lanes
    mov [rdi + Xxh64.v], r8
    mov [rdi + Xxh64.v + 8], r9
    mov [rdi + Xxh64.v + 16], r10
    mov [rdi + Xxh64.v + 24], r11
    ret

; nk_xxh64_update(state, buf, len)
nk_xxh64_update:
    test rdx, rdx
    jz .ret
    push rbx
    push r12
    mov rbx, rdi                        ; state
    mov r12, rdx                        ; bytes left
    add [rbx + Xxh64.total], rdx
    mov rcx, [rbx + Xxh64.memlen]
    lea rax, [rcx + rdx]
    cmp rax, 32
    jae .big
    lea rdi, [rbx + Xxh64.mem + rcx]    ; still less than a stripe: keep it
    mov rcx, rdx
    rep movsb
    mov [rbx + Xxh64.memlen], rax
    jmp .done
.big:
    mov r8, [rbx + Xxh64.v]
    mov r9, [rbx + Xxh64.v + 8]
    mov r10, [rbx + Xxh64.v + 16]
    mov r11, [rbx + Xxh64.v + 24]
    test rcx, rcx
    jz .direct
    lea rdi, [rbx + Xxh64.mem + rcx]    ; complete the waiting stripe
    neg rcx
    add rcx, 32
    sub r12, rcx
    rep movsb
    push rsi
    lea rsi, [rbx + Xxh64.mem]
    mov ecx, 1
    call xxh_stripes
    pop rsi
.direct:
    mov rcx, r12
    shr rcx, 5
    jz .store
    call xxh_stripes
.store:
    mov [rbx + Xxh64.v], r8
    mov [rbx + Xxh64.v + 8], r9
    mov [rbx + Xxh64.v + 16], r10
    mov [rbx + Xxh64.v + 24], r11
    and r12d, 31                        ; the rest waits in mem
    lea rdi, [rbx + Xxh64.mem]
    mov rcx, r12
    rep movsb
    mov [rbx + Xxh64.memlen], r12
.done:
    pop r12
    pop rbx
.ret:
    ret

; nk_xxh64_final(state) -> rax
nk_xxh64_final:
    mov rsi, rdi
    cmp qword [rsi + Xxh64.total], 32
    jb .short
    mov r8, [rsi + Xxh64.v]
    mov r9, [rsi + Xxh64.v + 8]
    mov r10, [rsi + Xxh64.v + 16]
    mov r11, [rsi + Xxh64.v + 24]
    call xxh_converge
    jmp .tail
.short:
    mov rax, P5
    add rax, [rsi + Xxh64.seed]
.tail:
    add rax, [rsi + Xxh64.total]
    mov rcx, [rsi + Xxh64.memlen]
    lea rsi, [rsi + Xxh64.mem]
    jmp xxh_tail

; =============================================================================
;  SHA-256
; =============================================================================

; nk_sha256_init(ctx)
nk_sha256_init:
    movdqa xmm0, [sha_iv]
    movdqa xmm1, [sha_iv + 16]
    movdqu [rdi + Sha256.h], xmm0
    movdqu [rdi + Sha256.h + 16], xmm1
    xor eax, eax
    mov [rdi + Sha256.total], rax
    mov [rdi + Sha256.buflen], rax
    ret

; nk_sha256_update(ctx, buf, len)
nk_sha256_update:
    test rdx, rdx
    jz .ret
    push rbx
    push r12
    push r13
    mov rbx, rdi                        ; ctx
    mov r13, rsi                        ; cursor
    mov r12, rdx                        ; bytes left
    add [rbx + Sha256.total], rdx
    mov rcx, [rbx + Sha256.buflen]
    lea rax, [rcx + rdx]
    cmp rax, 64
    jae .big
    lea rdi, [rbx + Sha256.buf + rcx]   ; less than a block: keep it
    mov rcx, rdx
    rep movsb
    mov [rbx + Sha256.buflen], rax
    jmp .done
.big:
    test rcx, rcx
    jz .direct
    lea rdi, [rbx + Sha256.buf + rcx]   ; complete the waiting block
    neg rcx
    add rcx, 64
    sub r12, rcx
    rep movsb
    mov r13, rsi
    mov rdi, rbx
    lea rsi, [rbx + Sha256.buf]
    mov edx, 1
    call [sha_blocks]
.direct:
    mov rdx, r12
    shr rdx, 6
    jz .rest
    mov rdi, rbx
    mov rsi, r13
    call [sha_blocks]
    mov rax, r12
    and rax, -64
    add r13, rax
.rest:
    and r12d, 63                        ; the rest waits in buf
    lea rdi, [rbx + Sha256.buf]
    mov rsi, r13
    mov rcx, r12
    rep movsb
    mov [rbx + Sha256.buflen], r12
.done:
    pop r13
    pop r12
    pop rbx
.ret:
    ret

; nk_sha256_final(ctx, out)
nk_sha256_final:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov rdx, [rbx + Sha256.buflen]
    mov byte [rbx + Sha256.buf + rdx], 0x80
    inc rdx
    xor eax, eax
    cmp rdx, 56
    jbe .pad
    lea rdi, [rbx + Sha256.buf + rdx]   ; no room for the length: one more block
    mov ecx, 64
    sub rcx, rdx
    rep stosb
    mov rdi, rbx
    lea rsi, [rbx + Sha256.buf]
    mov edx, 1
    call [sha_blocks]
    xor edx, edx
    xor eax, eax
.pad:
    lea rdi, [rbx + Sha256.buf + rdx]
    mov ecx, 56
    sub rcx, rdx
    rep stosb
    mov rax, [rbx + Sha256.total]
    shl rax, 3                          ; length in bits, big-endian
    bswap rax
    mov [rbx + Sha256.buf + 56], rax
    mov rdi, rbx
    lea rsi, [rbx + Sha256.buf]
    mov edx, 1
    call [sha_blocks]
%assign i 0
%rep 8
    mov eax, [rbx + Sha256.h + i*4]
    bswap eax
    mov [r12 + i*4], eax
%assign i i+1
%endrep
    pop r12
    pop rbx
    ret

; nk_sha256(buf, len, out)
nk_sha256:
    push rbx
    push r12
    push r13
    sub rsp, Sha256_size
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov rdi, rsp
    call nk_sha256_init
    mov rdi, rsp
    mov rsi, r12
    mov rdx, r13
    call nk_sha256_update
    mov rdi, rsp
    mov rsi, rbx
    call nk_sha256_final
    add rsp, Sha256_size
    pop r13
    pop r12
    pop rbx
    ret

; nk_sha256_impl(mode) -> rax = SHA_PLAIN or SHA_SHANI (the one now in use)
nk_sha256_impl:
    cmp rdi, SHA_PLAIN
    je .plain
    cmp rdi, SHA_SHANI
    je .try_ni
    lea rdi, [env_noni]                 ; SHA_AUTO: $NK_NO_SHANI set?
    call nk_getenv
    test rax, rax
    jz .try_ni
    cmp byte [rax], 0
    je .try_ni
    cmp byte [rax], '0'
    jne .plain
    cmp byte [rax + 1], 0
    jne .plain
.try_ni:
    mov edi, CPU_SHA
    call nk_cpu_has
    test rax, rax
    jz .plain
    mov edi, CPU_SSE41                  ; pblendw (every SHA-NI CPU has it)
    call nk_cpu_has
    test rax, rax
    jz .plain
    lea rax, [sha_blocks_ni]
    mov [sha_blocks], rax
    mov eax, SHA_SHANI
    ret
.plain:
    lea rax, [sha_blocks_plain]
    mov [sha_blocks], rax
    mov eax, SHA_PLAIN
    ret

; sha_blocks_select - the first block: choose a routine, then run it
sha_blocks_select:
    push rdi
    push rsi
    push rdx
    xor edi, edi
    call nk_sha256_impl
    pop rdx
    pop rsi
    pop rdi
    jmp [sha_blocks]

; -----------------------------------------------------------------------------
; sha_blocks_plain(state, data, nblocks) - FIPS 180-4, 64 rounds per block.
;   a..h live in r8d..r15d; the names move one register per round, so
;   8 rounds bring them back and the loop body is the same each time.
; -----------------------------------------------------------------------------
%define W(i)   [rsp + (i)*4]
sha_blocks_plain:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256 + 24
    mov [rsp + 256], rdi                ; state
    mov [rsp + 272], rdx                ; blocks left
.block:
    mov [rsp + 264], rsi                ; this block
%assign i 0
%rep 16
    mov eax, [rsi + i*4]
    bswap eax
    mov W(i), eax
%assign i i+1
%endrep
    mov ecx, 16
.schedule:                              ; W[t] = s1(W[t-2]) + W[t-7]
    mov eax, [rsp + rcx*4 - 15*4]       ;        + s0(W[t-15]) + W[t-16]
    mov ebx, eax
    ror ebx, 7
    mov edx, eax
    ror edx, 18
    xor ebx, edx
    shr eax, 3
    xor ebx, eax
    mov eax, [rsp + rcx*4 - 2*4]
    mov edx, eax
    ror edx, 17
    mov ebp, eax
    ror ebp, 19
    xor edx, ebp
    shr eax, 10
    xor edx, eax
    add ebx, edx
    add ebx, [rsp + rcx*4 - 16*4]
    add ebx, [rsp + rcx*4 - 7*4]
    mov [rsp + rcx*4], ebx
    inc ecx
    cmp ecx, 64
    jb .schedule

    mov r8d, [rdi]
    mov r9d, [rdi + 4]
    mov r10d, [rdi + 8]
    mov r11d, [rdi + 12]
    mov r12d, [rdi + 16]
    mov r13d, [rdi + 20]
    mov r14d, [rdi + 24]
    mov r15d, [rdi + 28]
    lea rdx, [sha_k]
    xor ebp, ebp                        ; round number
%xdefine A r8d
%xdefine B r9d
%xdefine C r10d
%xdefine D r11d
%xdefine E r12d
%xdefine F r13d
%xdefine G r14d
%xdefine H r15d
.rounds:
%assign j 0
%rep 8
    mov eax, E                          ; T1 = H + S1(E) + Ch(E,F,G) + K + W
    ror eax, 6
    mov ebx, E
    ror ebx, 11
    xor eax, ebx
    ror ebx, 14
    xor eax, ebx
    mov ecx, F
    xor ecx, G
    and ecx, E
    xor ecx, G
    add H, eax
    add H, ecx
    add H, [rdx + rbp*4 + j*4]
    add H, [rsp + rbp*4 + j*4]
    add D, H                            ; D += T1
    mov eax, A                          ; H = T1 + S0(A) + Maj(A,B,C)
    ror eax, 2
    mov ebx, A
    ror ebx, 13
    xor eax, ebx
    ror ebx, 9
    xor eax, ebx
    mov ecx, A
    or ecx, C
    and ecx, B
    mov ebx, A
    and ebx, C
    or ecx, ebx
    add H, eax
    add H, ecx
  %xdefine T_ H                         ; rename: (A..H) = (H, A, ..., G)
  %xdefine H G
  %xdefine G F
  %xdefine F E
  %xdefine E D
  %xdefine D C
  %xdefine C B
  %xdefine B A
  %xdefine A T_
%assign j j+1
%endrep
    add ebp, 8
    cmp ebp, 64
    jb .rounds

    mov rdi, [rsp + 256]
    add [rdi], r8d
    add [rdi + 4], r9d
    add [rdi + 8], r10d
    add [rdi + 12], r11d
    add [rdi + 16], r12d
    add [rdi + 20], r13d
    add [rdi + 24], r14d
    add [rdi + 28], r15d
    mov rsi, [rsp + 264]
    add rsi, 64
    dec qword [rsp + 272]
    jnz .block
    add rsp, 256 + 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
%undef W

; -----------------------------------------------------------------------------
; sha_blocks_ni(state, data, nblocks) - with the SHA extensions.
;   The state is kept as ABEF (xmm1) and CDGH (xmm2), the order
;   sha256rnds2 wants. Each group of 4 rounds adds K to 4 message words
;   (xmm0, the implicit operand) and runs sha256rnds2 twice; the next
;   message words are made 4 at a time in xmm3..xmm6 with sha256msg1 and
;   sha256msg2 while the rounds run.
; -----------------------------------------------------------------------------
sha_blocks_ni:
    movdqu xmm1, [rdi]                  ; DCBA (A in the low dword)
    movdqu xmm2, [rdi + 16]             ; HGFE
    pshufd xmm1, xmm1, 0xB1             ; CDAB
    pshufd xmm2, xmm2, 0x1B             ; EFGH
    movdqa xmm7, xmm1
    palignr xmm1, xmm2, 8               ; ABEF
    pblendw xmm2, xmm7, 0xF0            ; CDGH
    movdqa xmm8, [sha_bswap]
    lea rax, [sha_k]
.block:
    movdqa xmm9, xmm1                   ; keep the state to add it at the end
    movdqa xmm10, xmm2
%assign g 0
%rep 16
  %assign cur  3 + (g % 4)              ; xmm with W[4g .. 4g+3]
  %assign nxt  3 + ((g + 1) % 4)
  %assign prv  3 + ((g + 3) % 4)
  %if g < 4
    movdqu xmm0, [rsi + g*16]
    pshufb xmm0, xmm8
    movdqa xmm %+ cur, xmm0
  %else
    movdqa xmm0, xmm %+ cur
  %endif
    paddd xmm0, [rax + g*16]
    sha256rnds2 xmm2, xmm1, xmm0        ; 2 rounds
  %if g >= 3 && g <= 14                 ; finish W[4g+4 ..] (adds W[t-7])
    movdqa xmm7, xmm %+ cur
    palignr xmm7, xmm %+ prv, 4
    paddd xmm %+ nxt, xmm7
    sha256msg2 xmm %+ nxt, xmm %+ cur
  %endif
    pshufd xmm0, xmm0, 0x0E             ; the other two K+W
    sha256rnds2 xmm1, xmm2, xmm0        ; 2 more rounds
  %if g >= 1 && g <= 12                 ; start W[4g+12 ..]
    sha256msg1 xmm %+ prv, xmm %+ cur
  %endif
%assign g g+1
%endrep
    paddd xmm1, xmm9
    paddd xmm2, xmm10
    add rsi, 64
    dec rdx
    jnz .block
    pshufd xmm1, xmm1, 0x1B             ; FEBA
    pshufd xmm2, xmm2, 0xB1             ; DCHG
    movdqa xmm7, xmm1
    pblendw xmm1, xmm2, 0xF0            ; DCBA
    palignr xmm2, xmm7, 8               ; HGFE
    movdqu [rdi], xmm1
    movdqu [rdi + 16], xmm2
    ret

; =============================================================================
;  hex
; =============================================================================

; nk_hex_encode(dst, src, len) -> rax = dst
nk_hex_encode:
    mov rax, rdi
    lea r8, [hexdig]
    test rdx, rdx
    jz .end
.loop:
    movzx ecx, byte [rsi]
    mov r9d, ecx
    shr ecx, 4
    and r9d, 15
    mov cl, [r8 + rcx]
    mov [rdi], cl
    mov cl, [r8 + r9]
    mov [rdi + 1], cl
    inc rsi
    add rdi, 2
    dec rdx
    jnz .loop
.end:
    mov byte [rdi], 0
    ret

; =============================================================================
;  files
; =============================================================================

; feed_fd(fd, limit, state, update) - read up to limit bytes (unsigned: -1
;   is everything) from fd in BUFSZ pieces and call update(state, buf, n)
;   for each. rax = 0 or -errno. The buffer is on the stack (pages touched
;   in order, so the guard page is never jumped over).
feed_fd:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                        ; fd
    mov r12, rsi                        ; bytes still wanted
    mov r13, rdx                        ; state
    mov r14, rcx                        ; update routine
    mov ecx, BUFSZ / 4096
.probe:
    sub rsp, 4096
    or qword [rsp], 0
    dec ecx
    jnz .probe
.read:
    test r12, r12
    jz .eof
    mov edx, BUFSZ
    cmp r12, rdx
    cmovb rdx, r12
    mov edi, ebx
    mov rsi, rsp
    mov eax, SYS_read
    syscall
    cmp rax, -EINTR
    je .read
    test rax, rax
    js .out
    jz .eof
    sub r12, rax
    mov rdi, r13
    mov rsi, rsp
    mov rdx, rax
    call r14
    jmp .read
.eof:
    xor eax, eax
.out:
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; nk_xxh64_fd(fd, limit) -> rax = 0 / -errno, rdx = hash (seed 0)
nk_xxh64_fd:
    push rbx
    sub rsp, Xxh64_size
    mov rbx, rdi
    push rsi
    lea rdi, [rsp + 8]
    xor esi, esi
    call nk_xxh64_init
    mov rdi, rbx
    pop rsi
    mov rdx, rsp
    lea rcx, [nk_xxh64_update]
    call feed_fd
    xor edx, edx
    test rax, rax
    jnz .out
    mov rdi, rsp
    call nk_xxh64_final
    mov rdx, rax
    xor eax, eax
.out:
    add rsp, Xxh64_size
    pop rbx
    ret

; nk_sha256_fd(fd, out) -> rax = 0 / -errno
nk_sha256_fd:
    push rbx
    push r12
    sub rsp, Sha256_size + 8
    mov rbx, rdi
    mov r12, rsi
    mov rdi, rsp
    call nk_sha256_init
    mov rdi, rbx
    mov rsi, -1
    mov rdx, rsp
    lea rcx, [nk_sha256_update]
    call feed_fd
    test rax, rax
    jnz .out
    mov rdi, rsp
    mov rsi, r12
    call nk_sha256_final
    xor eax, eax
.out:
    add rsp, Sha256_size + 8
    pop r12
    pop rbx
    ret

; open_ro(path) -> rax = fd or -errno
open_ro:
    mov rsi, rdi
    mov edi, AT_FDCWD
    mov edx, O_RDONLY | O_CLOEXEC
    xor r10d, r10d
    mov eax, SYS_openat
    syscall
    ret

; nk_xxh64_file(path, limit) -> rax = 0 / -errno, rdx = hash
nk_xxh64_file:
    push rbx
    push r12
    push r13
    mov r12, rsi
    call open_ro
    xor edx, edx
    test rax, rax
    js .ret
    mov rbx, rax
    mov rdi, rax
    mov rsi, r12
    call nk_xxh64_fd
    mov r12, rax
    mov r13, rdx
    mov edi, ebx
    mov eax, SYS_close
    syscall
    mov rax, r12
    mov rdx, r13
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; nk_sha256_file(path, out) -> rax = 0 / -errno
nk_sha256_file:
    push rbx
    push r12
    push r13
    mov r12, rsi
    call open_ro
    test rax, rax
    js .ret
    mov rbx, rax
    mov rdi, rax
    mov rsi, r12
    call nk_sha256_fd
    mov r12, rax
    mov edi, ebx
    mov eax, SYS_close
    syscall
    mov rax, r12
.ret:
    pop r13
    pop r12
    pop rbx
    ret
