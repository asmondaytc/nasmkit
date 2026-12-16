---
tags: [macro, layer/simd]
layer: "[[simd.inc]]"
---
# cpu_require

Make sure an instruction-set extension is there: return if it is, otherwise print `error: this program needs a CPU with NAME` to stderr and exit with status 1.

## Syntax
```nasm
cpu_require FEATURE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FEATURE` | a `CPU_` constant of [[simd.inc]] | constant, register, `qword [mem]` |

## Result
- Returns only if the feature is usable. Otherwise the program ends (status 1).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, all `xmm`/`ymm` registers

## Example
```nasm
; cpu_require.asm - a program that needs AVX2 says so instead of crashing
%include "simd.inc"
%include "fmt.inc"

section .data
align 32
a: dd 1, 2, 3, 4, 5, 6, 7, 8
b: dd 10, 20, 30, 40, 50, 60, 70, 80

section .bss
alignb 32
out: resd 8

section .text
global _start
_start:
    cpu_require CPU_AVX2                ; no AVX2: message and exit status 1
    vmovdqa ymm0, [a]
    vpaddd ymm0, ymm0, [b]              ; eight additions
    vmovdqa [out], ymm0
    vzeroupper
    mov eax, [out]
    mov ebx, [out + 28]
    print "first %d, last %d\n", rax, rbx
    sys_exit 0
```
```text
first 11, last 88
```
On a CPU without AVX2 the program prints `error: this program needs a CPU with AVX2` instead, and `echo $?` shows 1.

## Notes
- Put it at the start of `_start` or `main`, before the first instruction that needs the feature: the alternative is a `SIGILL` crash ("Illegal instruction") somewhere later.
- Like [[fail]], it first leaves a full-screen terminal mode ([[term_raw]], ncurses) through the exit hook, so the message is readable.
- A program meant for other machines should rather [[cpu_has]] and fall back to an SSE2 version.

## Under the hood
[[nk_cpu_require]] calls `nk_cpu_has`, and if that gives 0, writes the message with `nk_fput_cstr` and `nk_cpu_name`, then calls `nk_exit` with 1.

## See also
- [[cpu_has]], [[cpu_name]], [[fail]]
- [[simd.inc]]
