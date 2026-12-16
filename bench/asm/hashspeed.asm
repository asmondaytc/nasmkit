; hashspeed.asm - hash 1 GiB in memory with xxh64 and SHA-256
; The buffer: 1 MiB from a 64-bit LCG (x = x*6364136223846793005 +
; 1442695040888963407, byte = top 8 bits), repeated 1024 times; the other
; languages build the same bytes, so the hashes must be equal.
;   xxh64_16M HEX           hash of the first 16 MiB (to compare with Python)
;   xxh64 HEX MB/s
;   sha256 HEX(first 8 bytes) MB/s
%include "fmt.inc"
%include "heap.inc"
%include "hash.inc"
%include "time.inc"
%include "args.inc"

%define MIB (1 << 20)
%define TOTAL (1024 * MIB)

section .bss
digest: resb 32

section .text
global _start
_start:
    args_init                           ; (hash.inc reads NK_NO_SHANI)
    mem_alloc TOTAL
    .if rax == 0
        fail "out of memory"
    .endif
    mov rbx, rax
    ; 1 MiB of LCG bytes
    mov rax, 1
    mov r8, 6364136223846793005
    mov r9, 1442695040888963407
    xor ecx, ecx
    .while rcx < MIB
        imul rax, r8
        add rax, r9
        mov rdx, rax
        shr rdx, 56
        mov [rbx + rcx], dl
        inc rcx
    .endw
    mov r12, 1
    .while r12 < 1024
        mov rdi, r12
        shl rdi, 20
        add rdi, rbx
        mem_copy rdi, rbx, MIB
        inc r12
    .endw
    xxh64 rbx, 16 * MIB, 0
    print "xxh64_16M %016x\n", rax
    ; xxh64 over 1 GiB
    time_mono
    mov r12, rax
    xxh64 rbx, TOTAL, 0
    mov r13, rax
    time_mono
    sub rax, r12
    mov rcx, rax
    mov rax, TOTAL
    mov rdx, 1000
    mul rdx
    div rcx                             ; bytes * 1000 / ns = MB/s
    print "xxh64 %016x %d\n", r13, rax
    ; SHA-256 over 1 GiB
    time_mono
    mov r12, rax
    sha256 rbx, TOTAL, digest
    time_mono
    sub rax, r12
    mov rcx, rax
    mov rax, TOTAL
    mov rdx, 1000
    mul rdx
    div rcx
    mov r13, rax
    mov rax, [digest]
    bswap rax                           ; the first 8 bytes, as hex digits in order
    print "sha256 %016x %d\n", rax, r13
    sys_exit 0
