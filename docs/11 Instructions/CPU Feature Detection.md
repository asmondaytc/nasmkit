---
tags: [instruction, concept]
---
# CPU Feature Detection

Not every x86-64 CPU has every instruction. Executing one the CPU lacks raises `SIGILL` (see [[UD2]]). Before using an extension beyond the x86-64 baseline (SSE2), either know your target machine or ask the CPU with [[CPUID]]; for AVX and later, also ask the operating system with [[XGETBV]]. In nasmkit programs, [[cpu_has]] ([[simd.inc]]) does both.

## The baseline and the "levels"
Every x86-64 CPU has the base integer instructions, x87, MMX, SSE and SSE2, `cmpxchg8b`, `cmov`, `rdtsc`. Linux distributions and compilers group later extensions into *microarchitecture levels*:

| Level | Adds | Roughly |
|---|---|---|
| x86-64 (v1) | baseline: SSE, SSE2 | every 64-bit CPU |
| x86-64-v2 | CX16, LAHF-SAHF, POPCNT, SSE3, SSSE3, SSE4.1, SSE4.2 | 2009+ (Nehalem, Bulldozer) |
| x86-64-v3 | AVX, AVX2, BMI1, BMI2, F16C, FMA, LZCNT, MOVBE, OSXSAVE | 2013+ (Haswell, Zen 1) |
| x86-64-v4 | AVX-512 F, BW, CD, DQ, VL | some Intel server/desktop CPUs, AMD Zen 4+ |

This machine (Ryzen 5 5600X, Zen 3) is x86-64-v3: no AVX-512.

## Where the bits are
`cpuid` with leaf in `eax` (and subleaf in `ecx`) returns feature bits in `ebx`, `ecx`, `edx`.

| Feature | Leaf | Register | Bit | Instructions it enables |
|---|---|---|---|---|
| TSC | 1 | EDX | 4 | `rdtsc` |
| CMOV | 1 | EDX | 15 | `cmovcc` (baseline) |
| SSE | 1 | EDX | 25 | `addps`, `movaps`, … |
| SSE2 | 1 | EDX | 26 | `addsd`, `paddd`, … (baseline) |
| SSE3 | 1 | ECX | 0 | `haddps`, `movddup`, `lddqu` |
| PCLMULQDQ | 1 | ECX | 1 | `pclmulqdq` |
| SSSE3 | 1 | ECX | 9 | `pshufb`, `pabsb`, `palignr`, `pmaddubsw` |
| FMA | 1 | ECX | 12 | `vfmadd231pd`, … |
| CX16 | 1 | ECX | 13 | `cmpxchg16b` |
| SSE4.1 | 1 | ECX | 19 | `roundsd`, `pminsd`, `pmulld`, `blendvps`, `ptest`, `pextrq` |
| SSE4.2 | 1 | ECX | 20 | `crc32`, `pcmpistri`, `pcmpgtq` |
| MOVBE | 1 | ECX | 22 | `movbe` |
| POPCNT | 1 | ECX | 23 | `popcnt` |
| AES | 1 | ECX | 25 | `aesenc`, `aesdec`, … |
| XSAVE | 1 | ECX | 26 | `xsave`, `xrstor` |
| OSXSAVE | 1 | ECX | 27 | the OS has enabled `xgetbv` (see below) |
| AVX | 1 | ECX | 28 | `vaddpd ymm…`, VEX encoding |
| F16C | 1 | ECX | 29 | `vcvtph2ps`, `vcvtps2ph` |
| RDRAND | 1 | ECX | 30 | `rdrand` |
| BMI1 | 7.0 | EBX | 3 | `andn`, `bextr`, `blsi`, `blsmsk`, `blsr`, `tzcnt` |
| AVX2 | 7.0 | EBX | 5 | 256-bit integer AVX, `vpermd`, gathers |
| BMI2 | 7.0 | EBX | 8 | `bzhi`, `pdep`, `pext`, `mulx`, `rorx`, `sarx`, `shlx`, `shrx` |
| ERMS | 7.0 | EBX | 9 | fast `rep movsb`/`stosb` ([[REP#Fast strings]]) |
| AVX512F | 7.0 | EBX | 16 | AVX-512 foundation |
| AVX512DQ | 7.0 | EBX | 17 | |
| RDSEED | 7.0 | EBX | 18 | `rdseed` |
| ADX | 7.0 | EBX | 19 | `adcx`, `adox` |
| AVX512BW | 7.0 | EBX | 30 | |
| AVX512VL | 7.0 | EBX | 31 | |
| SHA | 7.0 | EBX | 29 | `sha1rnds4`, `sha256rnds2`, … |
| RDPID | 7.0 | ECX | 22 | `rdpid` |
| FSRM | 7.0 | EDX | 4 | fast short `rep movsb` |
| LAHF-SAHF | 0x80000001 | ECX | 0 | `lahf`/`sahf` in 64-bit mode |
| ABM / LZCNT | 0x80000001 | ECX | 5 | `lzcnt` |
| PREFETCHW | 0x80000001 | ECX | 8 | `prefetchw` |
| RDTSCP | 0x80000001 | EDX | 27 | `rdtscp` |
| LM | 0x80000001 | EDX | 29 | 64-bit long mode |

"7.0" means leaf 7, subleaf 0 (`eax` = 7, `ecx` = 0). Check that the leaf exists first: leaf 0 returns the highest basic leaf in `eax`, leaf `0x80000000` the highest extended leaf.

## AVX needs the operating system too
The AVX bit says the CPU can execute AVX instructions. They are usable only if the OS saves and restores the `ymm` registers on context switches; otherwise they fault. The check:

1. CPUID 1 ECX bit 27 (**OSXSAVE**) = 1: the OS has enabled `XGETBV`.
2. `xor ecx, ecx` / `xgetbv` reads XCR0 into `edx:eax`. Bit 1 (SSE state) **and** bit 2 (AVX state) must both be 1: `(eax & 6) == 6`.
3. For AVX-512, XCR0 bits 5, 6, 7 (opmask, upper `zmm0`–`15`, `zmm16`–`31`) must also be set: `(eax & 0xE6) == 0xE6`.

Linux enables all state the CPU supports, so on Linux the check rarely fails, but it is the correct procedure (and it does fail in some VMs).

## A program that reports what is available
```nasm
; features.asm - which instruction-set extensions does this CPU (and OS) support?
%include "io.inc"

section .bss
leaf1_ecx:  resd 1
leaf1_edx:  resd 1
leaf7_ebx:  resd 1
leaf7_ecx:  resd 1
ext1_ecx:   resd 1
ext1_edx:   resd 1
xcr0:       resd 1

section .text

; feature "NAME", register-variable, bit
; prints "NAME yes" or "NAME no"
%macro feature 3
    print_lit %1, " "
    bt dword [%2], %3           ; CF = the feature bit
    jnc %%no
    print_lit "yes", 10
    jmp %%done
%%no:
    print_lit "no", 10
%%done:
%endmacro

global _start
_start:
    xor eax, eax                ; leaf 0: eax = highest basic leaf
    cpuid
    mov r12d, eax

    mov eax, 1                  ; leaf 1: basic feature flags
    cpuid
    mov [leaf1_ecx], ecx
    mov [leaf1_edx], edx

    cmp r12d, 7                 ; leaf 7 exists? (.bss is zero otherwise)
    jb  .no_leaf7
    mov eax, 7                  ; leaf 7, subleaf 0: extended features
    xor ecx, ecx                ; leaf 7 needs the subleaf in ecx
    cpuid
    mov [leaf7_ebx], ebx
    mov [leaf7_ecx], ecx
.no_leaf7:

    mov eax, 0x80000001         ; AMD/Intel extended leaf
    cpuid
    mov [ext1_ecx], ecx
    mov [ext1_edx], edx

    ; AVX also needs the OS to save the ymm registers on a context switch:
    ; OSXSAVE (leaf 1 ecx bit 27) says XGETBV may be used; XCR0 bits 1 and 2
    ; (SSE and AVX state) must both be set.
    mov dword [xcr0], 0
    bt dword [leaf1_ecx], 27
    jnc .no_xgetbv
    xor ecx, ecx                ; XCR0
    xgetbv                      ; edx:eax = XCR0
    mov [xcr0], eax
.no_xgetbv:

    feature "SSE      ", leaf1_edx, 25
    feature "SSE2     ", leaf1_edx, 26
    feature "SSE3     ", leaf1_ecx, 0
    feature "SSSE3    ", leaf1_ecx, 9
    feature "SSE4.1   ", leaf1_ecx, 19
    feature "SSE4.2   ", leaf1_ecx, 20
    feature "POPCNT   ", leaf1_ecx, 23
    feature "AES-NI   ", leaf1_ecx, 25
    feature "AVX (cpu)", leaf1_ecx, 28
    feature "FMA      ", leaf1_ecx, 12
    feature "F16C     ", leaf1_ecx, 29
    feature "MOVBE    ", leaf1_ecx, 22
    feature "CX16     ", leaf1_ecx, 13
    feature "RDRAND   ", leaf1_ecx, 30
    feature "AVX2     ", leaf7_ebx, 5
    feature "BMI1     ", leaf7_ebx, 3
    feature "BMI2     ", leaf7_ebx, 8
    feature "ADX      ", leaf7_ebx, 19
    feature "RDSEED   ", leaf7_ebx, 18
    feature "SHA      ", leaf7_ebx, 29
    feature "ERMS     ", leaf7_ebx, 9
    feature "AVX512F  ", leaf7_ebx, 16
    feature "RDPID    ", leaf7_ecx, 22
    feature "LZCNT/ABM", ext1_ecx, 5
    feature "LAHF64   ", ext1_ecx, 0
    feature "RDTSCP   ", ext1_edx, 27
    feature "OS saves xmm (XCR0.1)", xcr0, 1
    feature "OS saves ymm (XCR0.2)", xcr0, 2
    feature "OS saves zmm (XCR0.5)", xcr0, 5
    sys_exit 0
```
Output on this machine:
```text
SSE       yes
SSE2      yes
SSE3      yes
SSSE3     yes
SSE4.1    yes
SSE4.2    yes
POPCNT    yes
AES-NI    yes
AVX (cpu) yes
FMA       yes
F16C      yes
MOVBE     yes
CX16      yes
RDRAND    yes
AVX2      yes
BMI1      yes
BMI2      yes
ADX       yes
RDSEED    yes
SHA       yes
ERMS      yes
AVX512F   no
RDPID     yes
LZCNT/ABM yes
LAHF64    yes
RDTSCP    yes
OS saves xmm (XCR0.1) yes
OS saves ymm (XCR0.2) yes
OS saves zmm (XCR0.5) no
```

## Checking from the shell
The kernel decodes the same bits into the `flags` line of `/proc/cpuinfo`:
```sh
grep -m1 -o -w -E 'sse4_2|avx2|bmi2|avx512f|erms|fsrm' /proc/cpuinfo | sort -u
```
```text
avx2
bmi2
erms
fsrm
sse4_2
```
(`avx512f` is absent here.) Names differ slightly from the CPUID names: `pni` = SSE3, `abm` = LZCNT/POPCNT on AMD, `lahf_lm` = LAHF-SAHF, `cx16` = CMPXCHG16B, `sha_ni` = SHA. `ld.so --help` (glibc 2.33 and later) also prints which x86-64 levels are "supported".

## Using the result
- **Choose at start-up.** Run detection once, store the answer, and call through a function pointer or branch on a flag: `call [memcpy_impl]` set to an AVX2 or SSE2 version. See [[CALL]].
- **Or require it.** If your program is for your own machine, check once and `fail` with a clear message instead of dying with `SIGILL` later.
- **`lzcnt` on old CPUs** decodes as `bsr` (it is `rep bsr`) and gives a *different result* instead of faulting; `tzcnt` likewise decodes as `bsf`. Detection matters even when nothing crashes. See [[LZCNT]], [[TZCNT]].

## Notes
- `cpuid` overwrites `rbx` (callee-saved). The program above uses it freely because `_start` has no caller; inside a function called from C, save it.
- Inside a virtual machine the hypervisor controls what CPUID reports.
- A feature bit set by the CPU can be hidden by the kernel (boot parameters such as `clearcpuid=`); `/proc/cpuinfo` reflects that, raw `cpuid` may not.

## See also
- [[CPUID]]
- [[x86-64 Instruction Set]]
- [[SSE and SSE2 Overview]], [[AVX and AVX2]], [[AVX-512 Overview]], [[BMI1 and BMI2]]
- [[UD2]]: what an unsupported instruction looks like (SIGILL)
