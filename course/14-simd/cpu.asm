; cpu.asm - lesson 14: ask the CPU whether it has AVX2, then pick a version
; cpuid by hand first, then the simd.inc macro that does the same.
; The program prints the same lines on every x86-64 CPU: which version runs
; is decided at run time, and the versions must agree.
%include "simd.inc"
%include "fmt.inc"

COUNT equ 1003                          ; not a multiple of 4 or 8

section .bss
numbers:  resd COUNT
sum_impl: resq 1                        ; the chosen routine

section .text
global _start

; sum_sse2(rdi = array of int32, rsi = count) -> rax = the sum (sign-extended)
sum_sse2:
    pxor xmm0, xmm0
    xor ecx, ecx
.vector:
    lea rax, [rcx + 4]
    cmp rax, rsi
    ja .horizontal
    movdqu xmm1, [rdi + rcx*4]
    paddd xmm0, xmm1
    add rcx, 4
    jmp .vector
.horizontal:
    pshufd xmm1, xmm0, 0x4E
    paddd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    paddd xmm0, xmm1
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    add eax, [rdi + rcx*4]
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret

; sum_avx2: the same with eight lanes in a ymm register
sum_avx2:
    vpxor xmm0, xmm0, xmm0              ; a VEX write to xmm0 clears all of ymm0
    xor ecx, ecx
.vector:
    lea rax, [rcx + 8]
    cmp rax, rsi
    ja .horizontal
    vpaddd ymm0, ymm0, [rdi + rcx*4]    ; 8 int32 at once, any alignment
    add rcx, 8
    jmp .vector
.horizontal:
    vextracti128 xmm1, ymm0, 1          ; the upper 4 lanes
    vpaddd xmm0, xmm0, xmm1             ; 8 lanes -> 4
    vzeroupper                          ; done with ymm (see the lesson)
    pshufd xmm1, xmm0, 0x4E             ; then as in SSE2
    paddd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    paddd xmm0, xmm1
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    add eax, [rdi + rcx*4]
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret

; avx2_by_hand -> rax = 1 if AVX2 can be used, the long way
avx2_by_hand:
    push rbx                            ; cpuid writes ebx
    xor eax, eax
    cpuid                               ; eax = highest basic leaf
    cmp eax, 7
    jb .no
    mov eax, 1
    cpuid
    and ecx, (1 << 27) | (1 << 28)      ; OSXSAVE and AVX
    cmp ecx, (1 << 27) | (1 << 28)
    jne .no
    xor ecx, ecx
    xgetbv                              ; eax = XCR0: what the OS saves
    and eax, 6                          ; bit 1 xmm, bit 2 upper ymm
    cmp eax, 6
    jne .no
    mov eax, 7
    xor ecx, ecx
    cpuid
    bt ebx, 5                           ; leaf 7 EBX bit 5: AVX2
    jnc .no
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

_start:
    ; numbers[i] = i * 13 - 5000
    xor ecx, ecx
.fill:
    imul eax, ecx, 13
    sub eax, 5000
    mov [numbers + rcx*4], eax
    inc ecx
    cmp ecx, COUNT
    jb .fill

    call avx2_by_hand
    mov r12, rax
    cpu_has CPU_AVX2
    mov r13, rax
    .if r12 == r13
        print "cpuid by hand and cpu_has agree\n"
    .endif
    lea rax, [sum_sse2]                 ; SSE2: every x86-64 CPU has it
    .if r13 == 1
        lea rax, [sum_avx2]
    .endif
    mov [sum_impl], rax                 ; decided once, at start-up

    lea rdi, [numbers]
    mov esi, COUNT
    call [sum_impl]                     ; an indirect call through memory
    mov rbx, rax
    print "sum: %d\n", rbx

    lea rdi, [numbers]                  ; check against the SSE2 version
    mov esi, COUNT
    call sum_sse2
    .if rax == rbx
        print "the chosen version and the SSE2 version agree\n"
    .endif
    sys_exit 0
