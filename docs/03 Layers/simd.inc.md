---
tags: [layer]
---
# simd.inc

Which instruction-set extensions may this program use? [[cpu_has]] asks the CPU (and, for AVX and later, the operating system) once and answers 1 or 0; [[cpu_require]] stops a program politely when something is missing; [[cpu_name]] gives a feature's name for messages.

```nasm
%include "simd.inc"
    cpu_has CPU_AVX2            ; rax = 1 / 0
    cpu_require CPU_SSE41       ; or: "error: this program needs a CPU with SSE4.1"
```

## When to use it
Every x86-64 CPU has SSE2, so SSE2 code needs no check. Anything newer (SSSE3, SSE4.x, AVX, AVX2, AVX-512, POPCNT, BMI2 …) raises `SIGILL` on a CPU without it, or, for `lzcnt` and `tzcnt`, silently computes something else ([[LZCNT]]). A program that only runs on your own machine can [[cpu_require]] what it uses; a program for other machines checks with [[cpu_has]] at start-up and picks a version. [[Lesson 14 - SIMD, Many Numbers at Once]] teaches the vector instructions and this pattern.

## What it includes and needs
- Includes [[syscalls.inc]] only. The examples below also include [[fmt.inc]] for printing.
- Runtime: `lib/simd.asm` in `libnasmkit.a` (plus `io.o` for [[cpu_require]]'s message). No libc.

## Macros
| Macro | Does | `rax` |
|---|---|---|
| [[cpu_has]] `FEATURE` | is the feature usable? | 1 / 0 |
| [[cpu_require]] `FEATURE` | return if usable, else error message and exit status 1 | — |
| [[cpu_name]] `FEATURE` | the feature's name, for messages | address of a string |

## Features
| Constant | Instructions it allows (examples) |
|---|---|
| `CPU_SSE`, `CPU_SSE2` | baseline of x86-64: always 1 |
| `CPU_SSE3`, `CPU_SSSE3` | `haddps`, `lddqu`; `pshufb`, `palignr`, `phaddd` |
| `CPU_SSE41`, `CPU_SSE42` | `pmaxsd`, `pminud`, `ptest`, `roundsd`, `pblendvb`; `pcmpistri`, `crc32` |
| `CPU_AVX`, `CPU_AVX2` | 256-bit float `ymm` instructions; 256-bit integer, `vpbroadcastb`, gathers |
| `CPU_FMA`, `CPU_F16C` | `vfmadd231ps` …; half-float conversion |
| `CPU_AVX512F`, `CPU_AVX512DQ`, `CPU_AVX512BW`, `CPU_AVX512VL` | `zmm` registers, masks; byte/word ops; 128/256-bit forms |
| `CPU_POPCNT`, `CPU_LZCNT` | `popcnt`; `lzcnt` |
| `CPU_BMI1`, `CPU_BMI2` | `andn`, `tzcnt`, `blsr`; `pdep`, `pext`, `shlx`, `mulx` |
| `CPU_MOVBE`, `CPU_ADX`, `CPU_CX16` | `movbe`; `adcx`, `adox`; `cmpxchg16b` |
| `CPU_AES`, `CPU_PCLMULQDQ`, `CPU_SHA` | AES rounds; carry-less multiply; SHA-1/SHA-256 rounds |
| `CPU_RDRAND`, `CPU_RDSEED` | hardware random numbers |
| `CPU_ERMS`, `CPU_FSRM` | fast `rep movsb`/`stosb`; fast short `rep movsb` |
| `CPU_RDTSCP`, `CPU_RDPID` | `rdtscp`; `rdpid` |

The AVX and AVX-512 features count only when the OS saves the larger registers (OSXSAVE and XCR0, see [[XGETBV]]); `/proc/cpuinfo` follows the same rule, and `tests/checks/simd.sh` checks every constant against it.

## A complete program
Choose the AVX2 or the SSE2 version once, store its address, and call through it:

```nasm
; simd_layer.asm - choose a routine once at start-up, call it through a pointer
%include "simd.inc"
%include "fmt.inc"

section .data
text: db "count the e letters in this sentence, please, and then the rest of it"
LEN   equ $ - text

section .bss
count_impl: resq 1

section .text
global _start

; count_sse2(rdi = buffer, rsi = length, edx = byte 0-255) -> rax = matches
count_sse2:
    imul edx, edx, 0x01010101
    movd xmm1, edx
    pshufd xmm1, xmm1, 0                ; the byte in 16 lanes
    xor eax, eax
    xor ecx, ecx
.vec:
    lea r8, [rcx + 16]
    cmp r8, rsi
    ja .tail
    movdqu xmm0, [rdi + rcx]
    pcmpeqb xmm0, xmm1
    pmovmskb r9d, xmm0
.bits:
    test r9d, r9d
    jz .next
    inc rax
    lea r10d, [r9 - 1]
    and r9d, r10d
    jmp .bits
.next:
    add rcx, 16
    jmp .vec
.tail:
    cmp rcx, rsi
    jae .done
    cmp [rdi + rcx], dl                 ; dl = the byte (low byte of edx)
    jne .skip
    inc rax
.skip:
    inc rcx
    jmp .tail
.done:
    ret

; count_avx2: 32 lanes, popcnt on the mask (AVX2 CPUs all have POPCNT)
count_avx2:
    vmovd xmm1, edx
    vpbroadcastb ymm1, xmm1
    xor eax, eax
    xor ecx, ecx
.vec:
    lea r8, [rcx + 32]
    cmp r8, rsi
    ja .tail
    vpcmpeqb ymm0, ymm1, [rdi + rcx]
    vpmovmskb r9d, ymm0
    popcnt r9d, r9d
    add rax, r9
    add rcx, 32
    jmp .vec
.tail:
    vzeroupper
.tail_loop:
    cmp rcx, rsi
    jae .done
    cmp [rdi + rcx], dl
    jne .skip
    inc rax
.skip:
    inc rcx
    jmp .tail_loop
.done:
    ret

_start:
    lea rbx, [count_sse2]               ; SSE2: every x86-64 CPU
    cpu_has CPU_AVX2
    mov r12, rax
    cpu_has CPU_POPCNT
    and r12, rax                        ; both needed
    .if r12 == 1
        lea rbx, [count_avx2]
    .endif
    mov [count_impl], rbx               ; decided once

    lea rdi, [text]
    mov esi, LEN
    mov edx, 'e'
    call [count_impl]
    print "%d e's in %d bytes\n", rax, LEN
    sys_exit 0
```
```text
12 e's in 69 bytes
```

## How it works
A feature number is `word * 32 + bit`: the library stores seven 32-bit words from `cpuid` (leaf 1 ECX and EDX, leaf 7 EBX, ECX and EDX, leaf 0x80000001 ECX and EDX), and `0x100` / `0x200` in the number ask for the `ymm` / `zmm` register state as well. The detection runs on the first call (a few hundred cycles; `cpuid` is slow inside virtual machines) and is remembered.

## Pitfalls
- **Check once, outside loops.** `cpu_has` is cheap after the first call, but a call per element still costs. Decide at start-up and keep the answer in a register or variable, or store a routine's address and `call [ptr]`.
- **AVX2 implies nothing else officially.** Real AVX2 CPUs also have POPCNT, BMI1/2, FMA; checking each feature you use costs nothing and protects against odd virtual machines.
- **[[VZEROUPPER]]** after `ymm` code, before legacy SSE code or a call into other code.
- The library's own [[strlen]], [[str_chr]] and [[mem_eq]] use SSE2 only and need no check; [[mem_find]], [[mem_chr]] and the other memory searches of [[str.inc]] ask [[cpu_has]] themselves and use AVX2 when it is there.

## See also
- [[CPU Feature Detection]], [[CPUID]], [[XGETBV]]
- [[AVX and AVX2]], [[SSE and SSE2 Overview]], [[AVX-512 Overview]]
- [[Lesson 14 - SIMD, Many Numbers at Once]]
- [[libnasmkit Routines#lib/simd.asm]]
