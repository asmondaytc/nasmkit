; =============================================================================
;  lib/simd.asm - CPU feature detection for simd.inc                 (nasmkit)
; =============================================================================
;  nk_cpu_has(feature)      rax = 1 if usable, else 0
;  nk_cpu_require(feature)  returns if usable; else prints an error and exits 1
;  nk_cpu_name(feature)     rax = NUL-terminated name ("?" if unknown)
;
;  The first call runs cpuid (leaves 0, 1, 7.0, 0x80000000, 0x80000001) and
;  xgetbv, and stores seven feature words plus two "the OS saves ymm / zmm"
;  flags. Feature numbers: word * 32 + bit (+ 0x100 needs ymm state,
;  + 0x200 needs zmm state); see include/simd.inc.
;  System V ABI; rbx is saved around cpuid. Touches no xmm register.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "simd.inc"

extern nk_fput_cstr, nk_exit, nk_leave_screen

NWORDS equ 7

section .bss
cpu_words:  resd NWORDS                 ; the stored CPUID registers
cpu_ymm:    resb 1                      ; 1: AVX usable (CPU + OS)
cpu_zmm:    resb 1                      ; 1: AVX-512 state enabled by the OS
cpu_ready:  resb 1                      ; 1: detection has run

section .rodata
; the feature names, then a table of (feature number, name) pairs
n_sse:      db "SSE", 0
n_sse2:     db "SSE2", 0
n_sse3:     db "SSE3", 0
n_ssse3:    db "SSSE3", 0
n_sse41:    db "SSE4.1", 0
n_sse42:    db "SSE4.2", 0
n_avx:      db "AVX", 0
n_avx2:     db "AVX2", 0
n_fma:      db "FMA", 0
n_f16c:     db "F16C", 0
n_avx512f:  db "AVX-512F", 0
n_avx512dq: db "AVX-512DQ", 0
n_avx512bw: db "AVX-512BW", 0
n_avx512vl: db "AVX-512VL", 0
n_popcnt:   db "POPCNT", 0
n_lzcnt:    db "LZCNT", 0
n_bmi1:     db "BMI1", 0
n_bmi2:     db "BMI2", 0
n_movbe:    db "MOVBE", 0
n_adx:      db "ADX", 0
n_aes:      db "AES", 0
n_pclmul:   db "PCLMULQDQ", 0
n_sha:      db "SHA", 0
n_rdrand:   db "RDRAND", 0
n_rdseed:   db "RDSEED", 0
n_cx16:     db "CX16", 0
n_erms:     db "ERMS", 0
n_fsrm:     db "FSRM", 0
n_rdtscp:   db "RDTSCP", 0
n_rdpid:    db "RDPID", 0
n_unknown:  db "?", 0

align 8
name_table:                             ; dq feature number, address of name
    dq CPU_SSE, n_sse
    dq CPU_SSE2, n_sse2
    dq CPU_SSE3, n_sse3
    dq CPU_SSSE3, n_ssse3
    dq CPU_SSE41, n_sse41
    dq CPU_SSE42, n_sse42
    dq CPU_AVX, n_avx
    dq CPU_AVX2, n_avx2
    dq CPU_FMA, n_fma
    dq CPU_F16C, n_f16c
    dq CPU_AVX512F, n_avx512f
    dq CPU_AVX512DQ, n_avx512dq
    dq CPU_AVX512BW, n_avx512bw
    dq CPU_AVX512VL, n_avx512vl
    dq CPU_POPCNT, n_popcnt
    dq CPU_LZCNT, n_lzcnt
    dq CPU_BMI1, n_bmi1
    dq CPU_BMI2, n_bmi2
    dq CPU_MOVBE, n_movbe
    dq CPU_ADX, n_adx
    dq CPU_AES, n_aes
    dq CPU_PCLMULQDQ, n_pclmul
    dq CPU_SHA, n_sha
    dq CPU_RDRAND, n_rdrand
    dq CPU_RDSEED, n_rdseed
    dq CPU_CX16, n_cx16
    dq CPU_ERMS, n_erms
    dq CPU_FSRM, n_fsrm
    dq CPU_RDTSCP, n_rdtscp
    dq CPU_RDPID, n_rdpid
name_table_end:

msg_needs:  db "error: this program needs a CPU with ", 0
msg_nl:     db 10, 0

section .text
global nk_cpu_has, nk_cpu_require, nk_cpu_name

; -----------------------------------------------------------------------------
; cpu_detect - fill cpu_words, cpu_ymm, cpu_zmm; set cpu_ready.
;   Clobbers rax, rcx, rdx, r8; preserves rbx.
; -----------------------------------------------------------------------------
cpu_detect:
    push rbx
    xor eax, eax                        ; leaf 0: highest basic leaf
    cpuid
    mov r8d, eax
    mov eax, 1                          ; leaf 1: the classic feature flags
    cpuid
    mov [cpu_words + 0*4], ecx
    mov [cpu_words + 1*4], edx
    cmp r8d, 7                          ; leaf 7 exists?
    jb .no_leaf7
    mov eax, 7
    xor ecx, ecx                        ; subleaf 0
    cpuid
    mov [cpu_words + 2*4], ebx
    mov [cpu_words + 3*4], ecx
    mov [cpu_words + 4*4], edx
.no_leaf7:
    mov eax, 0x80000000                 ; highest extended leaf
    cpuid
    cmp eax, 0x80000001
    jb .no_ext
    mov eax, 0x80000001
    cpuid
    mov [cpu_words + 5*4], ecx
    mov [cpu_words + 6*4], edx
.no_ext:
    ; AVX needs the OS to save the ymm registers on a context switch:
    ; OSXSAVE (leaf 1 ECX bit 27) allows xgetbv; XCR0 bits 1 (SSE) and
    ; 2 (AVX) must be set, and for AVX-512 also bits 5, 6, 7.
    mov ecx, [cpu_words + 0*4]
    and ecx, (1 << 27) | (1 << 28)      ; OSXSAVE and AVX
    cmp ecx, (1 << 27) | (1 << 28)
    jne .done
    xor ecx, ecx                        ; XCR0
    xgetbv                              ; edx:eax = XCR0
    mov ecx, eax
    and ecx, 0x06
    cmp ecx, 0x06
    jne .done
    mov byte [cpu_ymm], 1
    and eax, 0xE6
    cmp eax, 0xE6
    jne .done
    mov byte [cpu_zmm], 1
.done:
    mov byte [cpu_ready], 1
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_cpu_has(feature) -> rax = 1 / 0
; -----------------------------------------------------------------------------
nk_cpu_has:
    cmp byte [cpu_ready], 0
    jne .ready
    call cpu_detect
.ready:
    xor eax, eax
    mov ecx, edi
    shr ecx, 5
    and ecx, 7                          ; word index
    cmp ecx, NWORDS
    jae .ret
    mov edx, [cpu_words + rcx*4]
    mov ecx, edi
    and ecx, 31                         ; bit
    bt edx, ecx
    jnc .ret
    test edi, 0x100                     ; needs ymm state?
    jz .yes
    cmp byte [cpu_ymm], 0
    je .ret
    test edi, 0x200                     ; needs zmm state?
    jz .yes
    cmp byte [cpu_zmm], 0
    je .ret
.yes:
    mov eax, 1
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_cpu_name(feature) -> rax = name
; -----------------------------------------------------------------------------
nk_cpu_name:
    lea rax, [name_table]
.scan:
    cmp [rax], rdi
    je .found
    add rax, 16
    lea rcx, [name_table_end]
    cmp rax, rcx
    jb .scan
    lea rax, [n_unknown]
    ret
.found:
    mov rax, [rax + 8]
    ret

; -----------------------------------------------------------------------------
; nk_cpu_require(feature) - return if usable, else error message and exit(1)
; -----------------------------------------------------------------------------
nk_cpu_require:
    push rdi
    call nk_cpu_has
    pop rdi
    test eax, eax
    jz .missing
    ret
.missing:
    push rdi
    call nk_leave_screen                ; so the message stays visible
    mov edi, STDERR
    lea rsi, [msg_needs]
    call nk_fput_cstr
    pop rdi
    call nk_cpu_name
    mov edi, STDERR
    mov rsi, rax
    call nk_fput_cstr
    mov edi, STDERR
    lea rsi, [msg_nl]
    call nk_fput_cstr
    mov edi, 1
    jmp nk_exit
