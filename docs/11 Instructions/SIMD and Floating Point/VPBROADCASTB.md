---
tags: [instruction, group/avx]
aliases: [VPBROADCASTW, VPBROADCASTD, VPBROADCASTQ, VBROADCASTSS, VBROADCASTSD]
---
# VPBROADCASTB

Copy one element into every lane of an `xmm` or `ymm` register: a byte (`vpbroadcastb`), word (`w`), dword (`d`) or qword (`q`) from the low lane of an `xmm` register or from memory. `vbroadcastss` and `vbroadcastsd` do the same for a float or a double. It is the first step of nearly every search: "compare 32 bytes with this byte" needs the byte in all 32 lanes.

**Forms:** `vpbroadcastb xmm1, xmm2/m8` · `vpbroadcastb ymm1, xmm2/m8` (and `w`/`m16`, `d`/`m32`, `q`/`m64`) · `vbroadcastss xmm1/ymm1, m32` (AVX), `vbroadcastss xmm1/ymm1, xmm2` (AVX2) · `vbroadcastsd ymm1, m64` (AVX), `ymm1, xmm2` (AVX2) · **Extension:** AVX2 (`vbroadcastss/sd` from memory: AVX)

## Operation
```text
vpbroadcastb ymm1, src:  t := src.byte[0];  for i in 0..31: ymm1.byte[i] := t
vpbroadcastd xmm1, src:  t := src.dword[0]; for i in 0..3:  xmm1.dword[i] := t;  ymm1[255:128] := 0
(VEX: bits above the destination width are zeroed)
```

## Flags
Not affected.

## Examples
Find a byte in 32 bytes at once, and broadcast a dword from memory:
```nasm
; vpbroadcastb.asm - fill a ymm register with one byte, then find it
%include "simd.inc"
%include "fmt.inc"

section .data
text: db "a needle in a haystack, a needle", 0, 0, 0   ; 35 bytes: 32 + 3 more
num:  dd 7

section .bss
alignb 32
out:  resb 32

section .text
global _start
_start:
    cpu_require CPU_AVX2
    mov eax, 'e'
    vmovd xmm0, eax
    vpbroadcastb ymm1, xmm0             ; 'e' in all 32 bytes
    vpcmpeqb ymm2, ymm1, [text]         ; 32 compares at once
    vpmovmskb ebx, ymm2                 ; 32 bits
    print "'e' mask: %032b\n", rbx
    vpbroadcastd ymm3, [num]            ; from memory: 8 x 7
    vmovdqa [out], ymm3
    vzeroupper
    mov eax, [out + 28]
    print "dword 7 after vpbroadcastd: %d\n", rax
    sys_exit 0
```
```text
'e' mask: 10011000000000000000000010011000
dword 7 after vpbroadcastd: 7
```
Bit *i* of the mask is byte *i*, so the binary number reads right to left: `'e'` is at bytes 3, 4, 7 and 27, 28, 31. The program stops with an error message on a CPU without AVX2 ([[cpu_require]]).

## Without AVX2
SSE2 has no broadcast instruction. Common replacements for a byte in `eax`:
```nasm
    imul eax, eax, 0x01010101   ; (eax = 0..255) the byte in all 4 bytes of eax
    movd xmm1, eax
    pshufd xmm1, xmm1, 0        ; dword 0 to all 4 dwords  (SSE2)

    movd xmm1, eax
    pxor xmm0, xmm0
    pshufb xmm1, xmm0           ; byte 0 to all 16 bytes   (SSSE3)
```
Both are used in [[Lesson 14 - SIMD, Many Numbers at Once]].

## Notes
- The source register form takes an `xmm` register even for a `ymm` destination: `vpbroadcastb ymm1, xmm0`, not `ymm0`. A general-purpose register is not accepted (AVX-512 adds `vpbroadcastb zmm, r32`); go through `vmovd xmm0, eax` first.
- Broadcasting from memory (`vpbroadcastd ymm0, [x]`) costs about the same as an ordinary load on recent CPUs; from a register, a shuffle.
- Like every VEX instruction, it zeroes the bits above the destination: `vpbroadcastb xmm1, xmm0` clears bits 255:128 of `ymm1`.
- Call [[VZEROUPPER]] after the `ymm` code, before legacy SSE code.

## See also
- [[AVX and AVX2]], [[PCMPEQB]], [[PMOVMSKB]], [[PSHUFB]], [[PSHUFD]]
- [[CPU Feature Detection]], [[cpu_has]]
