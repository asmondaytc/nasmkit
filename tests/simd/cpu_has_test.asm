; cpu_has_test.asm - print "linuxflag 1/0" for every simd.inc feature, so
; tests/checks/simd.sh can compare with the flags line of /proc/cpuinfo.
; Also checks cpu_name and an unknown feature number.
%include "simd.inc"
%include "fmt.inc"

section .rodata
; feature number, /proc/cpuinfo name (NUL-terminated, padded to 16)
%macro row 2
  dq %1
  db %2, 0
  times 15 - %strlen(%2) db 0
%endmacro
table:
  row CPU_SSE, "sse"
  row CPU_SSE2, "sse2"
  row CPU_SSE3, "pni"
  row CPU_SSSE3, "ssse3"
  row CPU_SSE41, "sse4_1"
  row CPU_SSE42, "sse4_2"
  row CPU_AVX, "avx"
  row CPU_AVX2, "avx2"
  row CPU_FMA, "fma"
  row CPU_F16C, "f16c"
  row CPU_AVX512F, "avx512f"
  row CPU_AVX512DQ, "avx512dq"
  row CPU_AVX512BW, "avx512bw"
  row CPU_AVX512VL, "avx512vl"
  row CPU_POPCNT, "popcnt"
  row CPU_LZCNT, "abm"
  row CPU_BMI1, "bmi1"
  row CPU_BMI2, "bmi2"
  row CPU_MOVBE, "movbe"
  row CPU_ADX, "adx"
  row CPU_AES, "aes"
  row CPU_PCLMULQDQ, "pclmulqdq"
  row CPU_SHA, "sha_ni"
  row CPU_RDRAND, "rdrand"
  row CPU_RDSEED, "rdseed"
  row CPU_CX16, "cx16"
  row CPU_ERMS, "erms"
  row CPU_FSRM, "fsrm"
  row CPU_RDTSCP, "rdtscp"
  row CPU_RDPID, "rdpid"
table_end:

section .text
global _start
_start:
    lea rbx, [table]
.next:
    cpu_has qword [rbx]
    mov r12, rax
    cpu_name qword [rbx]
    lea r13, [rbx + 8]
    print "%s %d %s\n", r13, r12, rax
    add rbx, 24
    lea rax, [table_end]
    cmp rbx, rax
    jb .next
    cpu_has 7*32 + 1                    ; no such word: must be 0
    mov r12, rax
    cpu_name 12345
    print "unknown %d %s\n", r12, rax
    cpu_require CPU_SSE2                ; always there: returns
    print "require sse2 returned\n"
    sys_exit 0
