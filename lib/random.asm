; =============================================================================
;  lib/random.asm - pseudo-random numbers (xoshiro256**) for random.inc
; =============================================================================
;  void   nk_rand_seed(seed)       deterministic: state from splitmix64(seed)
;  void   nk_rand_seed_os()        unpredictable: state from getrandom(2)
;  u64    nk_rand()                64 random bits (seeds from the OS first if
;                                  nothing was seeded yet)
;  u64    nk_rand_range(n)         uniform in [0, n), no bias (Lemire); n = 0 -> 0
;  double nk_rand_double()         uniform in [0, 1): xmm0, and its bits in rax
;  Not for cryptography (use getrandom directly for keys).
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

%define SYS_getrandom 318

section .bss
state:  resq 4
seeded: resb 1

section .text
global nk_rand_seed, nk_rand_seed_os, nk_rand, nk_rand_range, nk_rand_double

; splitmix64 step: rax = state in/out (rdi), result in rax; clobbers rcx, rdx
splitmix:
    mov rcx, 0x9E3779B97F4A7C15
    add rdi, rcx
    mov rax, rdi
    mov rdx, rax
    shr rdx, 30
    xor rax, rdx
    mov rcx, 0xBF58476D1CE4E5B9
    imul rax, rcx
    mov rdx, rax
    shr rdx, 27
    xor rax, rdx
    mov rcx, 0x94D049BB133111EB
    imul rax, rcx
    mov rdx, rax
    shr rdx, 31
    xor rax, rdx
    ret

nk_rand_seed:
    call splitmix
    mov [state], rax
    call splitmix
    mov [state + 8], rax
    call splitmix
    mov [state + 16], rax
    call splitmix
    mov [state + 24], rax
    mov byte [seeded], 1
    ret

nk_rand_seed_os:
    lea rdi, [state]
    mov esi, 32
    xor edx, edx
    mov eax, SYS_getrandom
    syscall
    cmp rax, 32
    je .ok
    rdtsc                               ; (very old kernel) fall back to the clock
    shl rdx, 32
    or rax, rdx
    mov rdi, rax
    jmp nk_rand_seed
.ok:
    mov rax, [state]                    ; all-zero state would stay zero
    or rax, [state + 8]
    or rax, [state + 16]
    or rax, [state + 24]
    jnz .done
    mov qword [state], 1
.done:
    mov byte [seeded], 1
    ret

; xoshiro256**: result = rotl(s1 * 5, 7) * 9, then advance the state
nk_rand:
    cmp byte [seeded], 0
    jne .go
    call nk_rand_seed_os
.go:
    mov rcx, [state + 8]
    lea rax, [rcx + rcx*4]              ; s1 * 5
    rol rax, 7
    lea rax, [rax + rax*8]              ; * 9
    mov rdx, rcx
    shl rdx, 17                         ; t = s1 << 17
    mov r8, [state]
    mov r9, [state + 16]
    mov r10, [state + 24]
    xor r9, r8                          ; s2 ^= s0
    xor r10, rcx                        ; s3 ^= s1
    xor rcx, r9                         ; s1 ^= s2
    xor r8, r10                         ; s0 ^= s3
    xor r9, rdx                         ; s2 ^= t
    rol r10, 45                         ; s3 = rotl(s3, 45)
    mov [state], r8
    mov [state + 8], rcx
    mov [state + 16], r9
    mov [state + 24], r10
    ret

nk_rand_range:
    test rdi, rdi
    jz .zero
    push rbx
    mov rbx, rdi                        ; n
.try:
    call nk_rand
    mul rbx                             ; rdx:rax = r * n
    cmp rax, rbx
    jae .done                           ; low part >= n: never biased
    mov r8, rax
    mov rax, rbx
    neg rax                             ; threshold = (2^64 - n) mod n
    push rdx
    xor edx, edx
    div rbx
    mov rcx, rdx
    pop rdx
    cmp r8, rcx
    jb .try                             ; in the biased sliver: draw again
.done:
    mov rax, rdx
    pop rbx
    ret
.zero:
    xor eax, eax
    ret

nk_rand_double:
    call nk_rand
    shr rax, 11                         ; 53 random bits
    cvtsi2sd xmm0, rax
    mov rax, 0x3CA0000000000000         ; 2^-53
    movq xmm1, rax
    mulsd xmm0, xmm1
    movq rax, xmm0
    ret
