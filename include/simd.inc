; =============================================================================
;  simd.inc - which instruction-set extensions can this program use? (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, no libc. The CPU is asked once (cpuid, and
;  xgetbv for the AVX register state); later calls read the stored answer.
;
;    cpu_has FEATURE          rax = 1 if the CPU (and, for AVX and later,
;                             the operating system) supports FEATURE, else 0
;    cpu_require FEATURE      return if FEATURE is there; otherwise print
;                             "error: this program needs a CPU with NAME"
;                             to stderr and exit with status 1
;    cpu_name FEATURE         rax = address of the feature's name, a
;                             NUL-terminated string such as "AVX2" ("?" for
;                             an unknown number)
;
;  FEATURE is one of the CPU_ constants below (or a register / qword [mem]
;  holding one). Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11; the xmm and
;  ymm registers are not touched.
;
;  CPU_SSE  CPU_SSE2  CPU_SSE3  CPU_SSSE3  CPU_SSE41  CPU_SSE42
;  CPU_AVX  CPU_AVX2  CPU_FMA  CPU_F16C
;  CPU_AVX512F  CPU_AVX512DQ  CPU_AVX512BW  CPU_AVX512VL
;  CPU_POPCNT  CPU_LZCNT  CPU_BMI1  CPU_BMI2  CPU_MOVBE  CPU_ADX
;  CPU_AES  CPU_PCLMULQDQ  CPU_SHA  CPU_RDRAND  CPU_RDSEED  CPU_CX16
;  CPU_ERMS  CPU_FSRM  CPU_RDTSCP  CPU_RDPID
;
;  Every x86-64 CPU has SSE and SSE2: cpu_has CPU_SSE2 is always 1.
; =============================================================================

%ifndef NASMKIT_SIMD_INC
%define NASMKIT_SIMD_INC

%include "syscalls.inc"

; A feature number is  word * 32 + bit, where "word" is one of the CPUID
; result registers the library stores:
;   0 = leaf 1 ECX      1 = leaf 1 EDX      2 = leaf 7 EBX     3 = leaf 7 ECX
;   4 = leaf 7 EDX      5 = 0x80000001 ECX  6 = 0x80000001 EDX
; plus CPU_NEED_YMM (the OS must save ymm registers: OSXSAVE + XCR0 bits 1, 2)
; or CPU_NEED_ZMM (also XCR0 bits 5, 6, 7 for AVX-512).
CPU_NEED_YMM  equ 0x100
CPU_NEED_ZMM  equ 0x300

CPU_SSE3      equ 0*32 + 0
CPU_PCLMULQDQ equ 0*32 + 1
CPU_SSSE3     equ 0*32 + 9
CPU_FMA       equ 0*32 + 12 | CPU_NEED_YMM
CPU_CX16      equ 0*32 + 13
CPU_SSE41     equ 0*32 + 19
CPU_SSE42     equ 0*32 + 20
CPU_MOVBE     equ 0*32 + 22
CPU_POPCNT    equ 0*32 + 23
CPU_AES       equ 0*32 + 25
CPU_AVX       equ 0*32 + 28 | CPU_NEED_YMM
CPU_F16C      equ 0*32 + 29 | CPU_NEED_YMM
CPU_RDRAND    equ 0*32 + 30
CPU_SSE       equ 1*32 + 25
CPU_SSE2      equ 1*32 + 26
CPU_BMI1      equ 2*32 + 3
CPU_AVX2      equ 2*32 + 5 | CPU_NEED_YMM
CPU_BMI2      equ 2*32 + 8
CPU_ERMS      equ 2*32 + 9
CPU_AVX512F   equ 2*32 + 16 | CPU_NEED_ZMM
CPU_AVX512DQ  equ 2*32 + 17 | CPU_NEED_ZMM
CPU_RDSEED    equ 2*32 + 18
CPU_ADX       equ 2*32 + 19
CPU_SHA       equ 2*32 + 29
CPU_AVX512BW  equ 2*32 + 30 | CPU_NEED_ZMM
CPU_AVX512VL  equ 2*32 + 31 | CPU_NEED_ZMM
CPU_RDPID     equ 3*32 + 22
CPU_FSRM      equ 4*32 + 4
CPU_LZCNT     equ 5*32 + 5
CPU_RDTSCP    equ 6*32 + 27

%ifndef NASMKIT_BUILDING_LIB
extern nk_cpu_has, nk_cpu_require, nk_cpu_name
%endif

%macro cpu_has 1.nolist
  __nk_load_c %1
  call nk_cpu_has
%endmacro
%macro cpu_require 1.nolist
  __nk_load_c %1
  call nk_cpu_require
%endmacro
%macro cpu_name 1.nolist
  __nk_load_c %1
  call nk_cpu_name
%endmacro

%endif ; NASMKIT_SIMD_INC
