---
tags: [instruction, simd, avx512, family]
---
# AVX-512 Overview

AVX-512 widens the vector registers to 512 bits, doubles their number to 32, and adds eight **mask registers** that make every lane of every instruction optionally conditional. It is encoded with the 4-byte **EVEX** prefix. It is found in Intel Skylake-SP/Xeon, Ice Lake, Tiger Lake, Sapphire Rapids and later server parts, and in AMD Zen 4 and Zen 5.

**This machine (Ryzen 5 5600X, Zen 3) has no AVX-512.** The examples in this note were assembled with NASM 3.01 and disassembled with objdump, but they could not be run here: executing any AVX-512 instruction on this CPU ends the program with `SIGILL`. Treat this note as a reference for reading and writing AVX-512 code for other machines, and always check for it with CPUID before use ([[CPU Feature Detection]]: leaf 7, EBX bit 16 for AVX512F, and `xgetbv` for the OS-enabled `opmask`/`zmm` state).

## What it adds

| Feature | Details |
|---|---|
| `zmm0`–`zmm31` | 512 bits; `ymm`/`xmm` 0–31 are their low parts. `xmm16`–`xmm31` and `ymm16`–`ymm31` exist only with EVEX encoding. |
| `k0`–`k7` | 64-bit mask registers, one bit per lane. `k0` as a write mask means "no mask". |
| merge-masking `{k1}` | lanes whose mask bit is 0 keep the old destination value |
| zero-masking `{k1}{z}` | lanes whose mask bit is 0 are set to zero |
| embedded broadcast `{1to16}` | a scalar memory operand is used in every lane, without a separate broadcast |
| embedded rounding `{rn-sae}` `{rd-sae}` `{ru-sae}` `{rz-sae}` | per-instruction rounding mode (register operands, 512-bit or scalar), overriding MXCSR |
| `{sae}` | suppress all exceptions for this instruction |
| compare into masks | `vcmpps k1, zmm0, zmm1, imm8`, `vpcmpd k1, …`: results go to a mask register, not a vector |
| new operations | `vpternlogd` (any 3-input bitwise function), `vpcompressd`/`vpexpandd`, `vpermt2d`, conflict detection, unsigned and 64-bit integer conversions, `vpmullq`, `vpsraq`, `vrcp14ps`, `vgetexpps`, `vscalefps`, scatters (`vpscatterdd`) |
| disp8×N | 1-byte displacements are scaled by the operand size, so `[rax + 256]` with `zmm` still encodes in one byte |

The EVEX forms also work on `xmm` and `ymm` registers (AVX512VL), so masking and the extra registers can be used without 512-bit vectors.

## Subsets

AVX-512 is a family; CPUs implement different subsets, each with its own CPUID bit:

| Subset | Adds |
|---|---|
| F (Foundation) | 32-/64-bit integer and float operations on `zmm`, masks |
| CD | conflict detection (`vpconflictd`, `vplzcntd`) |
| VL | EVEX forms of 128- and 256-bit operations |
| BW | byte and word integer operations, 64-bit masks |
| DQ | 64-bit integer multiply and conversions, more float ops |
| IFMA, VBMI, VBMI2, VNNI, BITALG, VPOPCNTDQ, BF16, FP16, VP2INTERSECT | specialised operations (52-bit integer FMA, byte permutes, dot products for AI, popcount…) |

Intel's AVX10 (2023 onward) regroups these into versioned levels.

## Mask register instructions

| Instruction | Does |
|---|---|
| `kmovw k1, eax` / `kmovw eax, k1` (also `b`, `d`, `q`) | move between a mask and a general register or memory |
| `kandw`, `korw`, `kxorw`, `kxnorw`, `kandnw`, `knotw` | mask logic |
| `kortestw k1, k2` | OR the masks; ZF = result is 0, CF = result is all ones |
| `ktestw` | AND test, like `ptest` |
| `kshiftlw`, `kshiftrw` | shift a mask |
| `kunpckbw` | concatenate two masks |
| `kaddw` | add masks (DQ/BW) |

## Syntax by example

```nasm
; avx512.asm - AVX-512 syntax (assembles; needs an AVX-512 CPU to run)
%include "syscalls.inc"
section .rodata
align 64
vals:   dd 1.0, -2.0, 3.0, -4.0, 5.0, -6.0, 7.0, -8.0
        dd 9.0, -10.0, 11.0, -12.0, 13.0, -14.0, 15.0, -16.0
two:    dd 2.0
section .bss
alignb 64
out:    resd 16
section .text
global _start
_start:
    vmovaps zmm0, [vals]                ; 16 floats
    vxorps zmm1, zmm1, zmm1
    vcmpps k1, zmm0, zmm1, 14           ; k1 = lanes where x > 0 (_CMP_GT_OS)
    vmulps zmm2{k1}{z}, zmm0, [two]{1to16}   ; positive lanes * 2, others zeroed
    vaddps zmm3, zmm0, zmm0, {rz-sae}   ; rounding mode in the instruction
    vmovaps [out], zmm2
    kmovw eax, k1                       ; mask bits to a GPR
    vpaddd zmm4{k1}, zmm4, zmm4         ; merge-masking: other lanes kept
    vpternlogd zmm5, zmm5, zmm5, 0xFF   ; all ones
    vcvtusi2sd xmm6, xmm6, rax          ; unsigned 64-bit -> double
    vpcompressd [out]{k1}, zmm0
    vmovdqu8 zmm7{k2}, [vals]           ; AVX512BW
    sys_exit 0
```

objdump shows how NASM encoded it (every instruction starts with the EVEX byte `62`, except `kmovw`, which is VEX):

```text
  401000:	62 f1 7c 48 28 05 f6 	vmovaps zmm0,ZMMWORD PTR [rip+0xff6]
  40100a:	62 f1 74 48 57 c9    	vxorps zmm1,zmm1,zmm1
  401010:	62 f1 7c 48 c2 c9 0e 	vcmpgtps k1,zmm0,zmm1
  401017:	62 f1 7c d9 59 15 1f 	vmulps zmm2{k1}{z},zmm0,DWORD BCST [rip+0x101f]
  401021:	62 f1 7c 78 58 d8    	vaddps zmm3,zmm0,zmm0{rz-sae}
  401027:	62 f1 7c 48 29 15 4f 	vmovaps ZMMWORD PTR [rip+0x204f],zmm2
  401031:	c5 f8 93 c1          	kmovw  eax,k1
  401035:	62 f1 5d 49 fe e4    	vpaddd zmm4{k1},zmm4,zmm4
  40103b:	62 f3 55 48 25 ed ff 	vpternlogd zmm5,zmm5,zmm5,0xff
  401042:	62 f1 cf 08 7b f0    	vcvtusi2sd xmm6,xmm6,rax
  401048:	62 f2 7d 49 8b 05 2e 	vpcompressd ZMMWORD PTR [rip+0x202e]{k1},zmm0
  401052:	62 f1 7f 4a 6f 3d a4 	vmovdqu8 zmm7{k2},ZMMWORD PTR [rip+0xfa4]
```

Running it on this machine:

```text
$ ./build/avx512; echo "exit status $?"
Illegal instruction
exit status 132
```

What the example would do on an AVX-512 CPU:

- `vcmpps k1, zmm0, zmm1, 14`: predicate 14 is "greater than" (`_CMP_GT_OS`); `k1` gets bit *i* set where `vals[i] > 0`, here `0101010101010101b` = `0x5555`.
- `vmulps zmm2{k1}{z}, zmm0, [two]{1to16}`: multiply the positive lanes by 2.0 read once from memory and broadcast; other lanes become 0. Result: `{2, 0, 6, 0, 10, 0, …}`.
- `vaddps …, {rz-sae}`: this one addition rounds toward zero, whatever MXCSR says. NASM writes the rounding operand last; objdump shows it on the last source.
- `vpaddd zmm4{k1}, …`: merge-masking; lanes with a 0 mask bit keep their old value.
- `vpternlogd zmm5, zmm5, zmm5, 0xFF`: the immediate is the truth table of a 3-input function; `0xFF` is "always 1", the AVX-512 way to set all bits.
- `vcvtusi2sd`: the unsigned 64-bit conversion that SSE lacks ([[Conversion Instructions#Unsigned 64-bit integers]]).
- `vpcompressd [out]{k1}, zmm0`: store only the selected lanes, packed together. A one-instruction filter.
- `vmovdqu8 zmm7{k2}, [vals]` needs AVX512BW (byte granularity masks). Masked-off lanes are not read, so a masked load can safely stop at the end of a buffer.

## Practical notes

- Align 512-bit data to 64 bytes (`align 64`) for `vmovaps`/`vmovdqa32`; a 64-byte access that is aligned is also exactly one cache line.
- The integer moves are typed by element size because of masking: `vmovdqa32`, `vmovdqa64`, `vmovdqu8`, `vmovdqu16`, `vmovdqu32`, `vmovdqu64`.
- Logic instructions are typed too: `vpandd`/`vpandq`, `vpxord`/`vpxorq` (the element size matters for masking).
- `vzeroupper` is still needed before legacy SSE code; it also clears bits 511..128 of `zmm0`–`zmm15`.
- Upper registers `zmm16`–`zmm31` have no legacy encoding at all, so code that uses only them never needs `vzeroupper`.
- Some Intel CPUs reduce their clock frequency while running heavy 512-bit code. Zen 4 executes 512-bit operations as two 256-bit halves without a frequency penalty.
- All `zmm` and `k` registers are caller-saved in the System V ABI.

## See also
- [[AVX and AVX2]], [[FMA Instructions]]
- [[SSE and SSE2 Overview]]
- [[CPU Feature Detection]]
- [[x86-64 Instruction Set]]
