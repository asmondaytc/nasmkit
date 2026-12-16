---
tags: [instruction, simd, avx, family]
---
# AVX and AVX2

AVX (Sandy Bridge, 2011; AMD Bulldozer) widened the SIMD registers to 256 bits (`ymm0`–`ymm15`) and introduced the **VEX** encoding, which gives every SSE instruction a three-operand form. AVX2 (Haswell, 2013; AMD Excavator/Zen) extended the integer instructions to 256 bits and added gathers and cross-lane permutes. This machine (Zen 3) has both, plus FMA ([[FMA Instructions]]) and F16C.

Check for them before use if the program may run on other machines: CPUID leaf 1 ECX bit 28 (AVX), leaf 7 EBX bit 5 (AVX2), and the OS must have enabled the `ymm` state (OSXSAVE + `xgetbv`). See [[CPU Feature Detection]]. Without it, the instructions raise `SIGILL`.

## What VEX changes

| | Legacy SSE | VEX (AVX) |
|---|---|---|
| Spelling | `addps xmm0, xmm1` | `vaddps xmm0, xmm1, xmm2` or `vaddps ymm0, ymm1, ymm2` |
| Operands | destination = first source | separate destination; the sources are not changed |
| Width | 128 | 128 (`xmm`) or 256 (`ymm`) |
| Bits above the destination width | kept | **zeroed** up to bit 255 (and beyond on AVX-512 CPUs) |
| Memory operands | packed ones must be 16-aligned | any alignment, except `vmovaps`/`vmovapd`/`vmovdqa`/`vmovntdq` |
| Immediate shuffles | `shufps xmm0, xmm1, imm` | `vshufps ymm0, ymm1, ymm2, imm` |
| Scalar ops | `addsd xmm0, xmm1` | `vaddsd xmm0, xmm1, xmm2`: lane 0 computed, bits 127..64 from `xmm1` |

Practically every SSE instruction has a `v` form: `vmovaps`, `vpxor`, `vpshufb`, `vcvtsi2sd xmm0, xmm0, rax`, `vucomisd`, `vroundsd`. The three-operand form saves the copies that two-operand code needs (`movaps xmm2, xmm0` before `addps xmm2, xmm1`).

Do not mix legacy SSE and 256-bit AVX code: execute [[VZEROUPPER]] after using `ymm` registers and before legacy SSE code or a call to C. [[SSE and SSE2 Overview#Two encodings - legacy SSE and VEX]] explains why.

## The 256-bit register is two 128-bit lanes

Most 256-bit instructions behave as two independent 128-bit instructions, one on each half ("lane"). For arithmetic that does not matter. For shuffles it does: `vpshufd ymm0, ymm1, 0x4E` swaps the qwords **within each half**, not across the register. The instructions that cross lanes:

| Instruction | Operands | Does | Ext. |
|---|---|---|---|
| `vperm2f128` / `vperm2i128` | `ymm, ymm, ymm/m256, imm8` | each half of the result = any half of either source, or zero | AVX / AVX2 |
| `vinsertf128` / `vinserti128` | `ymm, ymm, xmm/m128, imm8` | replace the low (0) or high (1) half | AVX / AVX2 |
| `vextractf128` / `vextracti128` | `xmm/m128, ymm, imm8` | read the low (0) or high (1) half | AVX / AVX2 |
| `vbroadcastss` / `vbroadcastsd` | `ymm, m32/m64` (AVX); `ymm, xmm` (AVX2) | one float/double to all lanes | AVX |
| `vbroadcastf128` / `vbroadcasti128` | `ymm, m128` | 128 bits to both halves | AVX / AVX2 |
| `vpbroadcastb/w/d/q` | `xmm/ymm, xmm/m` | one integer element to all lanes ([[VPBROADCASTB]]) | AVX2 |
| `vpermq` / `vpermpd` | `ymm, ymm/m256, imm8` | any of 4 qwords to each position (2-bit fields as `pshufd`) | AVX2 |
| `vpermd` / `vpermps` | `ymm, ymm(index), ymm/m256` | any of 8 dwords to each position; indexes in the **first source** | AVX2 |

`vperm2f128` imm8: bits 1–0 choose the low half of the result (0 = src1 low, 1 = src1 high, 2 = src2 low, 3 = src2 high), bits 5–4 the high half, bit 3 / bit 7 zero the low / high half.

Checked with gdb (`qa: dq 0, 1, 2, 3`, `qb: dq 10, 11, 12, 13`, `da: dd 0, 10, …, 70`, `idx: dd 7, 6, …, 0`):

```nasm
    vmovdqa ymm1, [qa]
    vmovdqa ymm2, [qb]
    vperm2f128 ymm0, ymm1, ymm2, 0x21   ; {2, 3, 10, 11}  low = ymm1 high, high = ymm2 low
    vpermq ymm3, ymm1, 0x1B             ; {3, 2, 1, 0}    reversed across the halves
    vpshufd ymm9, ymm1, 0x4E            ; {1, 0, 3, 2}    swapped within each half only
    vinserti128 ymm10, ymm1, xmm2, 1    ; {0, 1, 10, 11}
    vmovdqa ymm4, [idx]
    vpermd ymm5, ymm4, [da]             ; {70, 60, 50, 40, 30, 20, 10, 0}
    vpbroadcastd ymm11, [da + 4]        ; {10, 10, 10, 10, 10, 10, 10, 10}
```

## The instruction groups

| Group | Examples | Ext. |
|---|---|---|
| 256-bit float arithmetic | `vaddps`, `vmulpd`, `vdivps`, `vsqrtpd`, `vmaxps`, `vrcpps`, `vhaddpd`, `vaddsubps`, `vdpps` | AVX |
| 256-bit float logic, compare, blend | `vandps`, `vxorpd`, `vcmpps` (32 predicates), `vblendps`, `vblendvpd`, `vtestps` | AVX |
| conversions | `vcvtdq2pd ymm, xmm`, `vcvtpd2ps xmm, ymm`, `vcvtps2ph`, `vcvtph2ps` | AVX, F16C |
| rounding | `vroundps ymm, ymm, imm8` | AVX |
| moves | `vmovaps`, `vmovups`, `vmovdqa`, `vmovdqu`, `vmovntps`, `vlddqu` | AVX |
| masked load/store | `vmaskmovps`, `vmaskmovpd` (AVX), `vpmaskmovd`, `vpmaskmovq` (AVX2) | AVX / AVX2 |
| in-lane permutes | `vpermilps`, `vpermilpd` (imm8 or a variable index register) | AVX |
| 256-bit integer arithmetic | `vpaddd`, `vpsubb`, `vpaddusb`, `vpmulld`, `vpmaddwd`, `vpsadbw`, `vpabsb`, `vpavgb`, `vpminud` | AVX2 |
| 256-bit integer compare, logic | `vpcmpeqb`, `vpcmpgtq`, `vpand`, `vpxor`, `vpmovmskb r32, ymm`, `vptest` | AVX2 |
| 256-bit shuffles | `vpshufb`, `vpshufd`, `vpunpcklbw`, `vpalignr`, `vpblendd`, `vpblendvb`, `vpacksswb` | AVX2 |
| widening | `vpmovzxbw ymm, xmm`, `vpmovsxdq` | AVX2 |
| variable shifts | `vpsllvd`, `vpsllvq`, `vpsrlvd`, `vpsrlvq`, `vpsravd`: each element by its own count | AVX2 |
| gathers | `vgatherdps`, `vgatherdpd`, `vgatherqps`, `vgatherqpd`, `vpgatherdd`, `vpgatherdq`, `vpgatherqd`, `vpgatherqq` | AVX2 |
| state | `vzeroupper`, `vzeroall` | AVX |

`vpmovmskb eax, ymm0` gives 32 mask bits, one per byte, which makes [[PMOVMSKB]]-style scanning twice as wide.

## A complete program

```nasm
; avx.asm - AVX doubles and AVX2 integers in 256-bit ymm registers
%include "ccall.inc"
extern printf

N equ 16

section .rodata
align 32
vals:   dq 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0
scale:  dq 0.5
ints:   dd 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16
cstr fmt_d, "scaled: %.1f %.1f %.1f %.1f %.1f %.1f %.1f %.1f", 10
cstr fmt_i, "sum of 1..16 = %d", 10

section .bss
alignb 32
out:    resq 8

section .text
global main
cfunc main
    ; out[i] = vals[i] * scale + 1.0, four doubles per instruction
    vbroadcastsd ymm2, [scale]      ; ymm2 = {0.5, 0.5, 0.5, 0.5}
    mov rax, __?float64?__(1.0)
    vmovq xmm3, rax
    vbroadcastsd ymm3, xmm3         ; AVX2 form: broadcast from a register
    vmulpd ymm0, ymm2, [vals]       ; three operands: ymm0 = ymm2 * mem
    vaddpd ymm0, ymm0, ymm3
    vmovapd [out], ymm0
    vmulpd ymm1, ymm2, [vals + 32]
    vaddpd ymm1, ymm1, ymm3
    vmovapd [out + 32], ymm1
    vzeroupper                      ; before calling non-AVX code
    ccallf printf, {fmt_d}, {qword [out], qword [out+8], qword [out+16], qword [out+24], qword [out+32], qword [out+40], qword [out+48], qword [out+56]}

    ; AVX2: sum 16 ints, eight lanes at a time
    vpxor ymm0, ymm0, ymm0
    xor eax, eax
.loop:
    vpaddd ymm0, ymm0, [ints + rax*4]
    add eax, 8
    cmp eax, N
    jb .loop
    vextracti128 xmm1, ymm0, 1      ; upper 128 bits
    vpaddd xmm0, xmm0, xmm1         ; 8 lanes -> 4
    vpshufd xmm1, xmm0, 0x4E        ; swap 64-bit halves
    vpaddd xmm0, xmm0, xmm1         ; 4 -> 2
    vpshufd xmm1, xmm0, 0xB1        ; swap neighbours
    vpaddd xmm0, xmm0, xmm1         ; 2 -> 1
    vmovd ebx, xmm0
    vzeroupper
    ccall printf, fmt_i, rbx
    xor eax, eax
cret
```
```text
scaled: 1.5 2.0 2.5 3.0 3.5 4.0 4.5 5.0
sum of 1..16 = 136
```

Points to notice:

- `vbroadcastsd ymm2, [scale]` fills all four lanes from one double. The register form `vbroadcastsd ymm3, xmm3` needs AVX2.
- `vmulpd ymm0, ymm2, [vals]`: three operands, and the memory operand may be unaligned (the data is aligned anyway, with `align 32`).
- `vmovapd [out], ymm0` requires 32-byte alignment: `alignb 32` in `.bss`.
- The integer sum reduces 8 lanes to 1: first the two 128-bit halves (`vextracti128` + `vpaddd`), then within 128 bits with `vpshufd` + `vpaddd` twice ([[Packed Floating-Point Arithmetic#The horizontal sum idiom]]).
- `vzeroupper` before each `printf` call.
- [[ccallf]] passes the eight doubles in `xmm0`–`xmm7` and sets `al = 8`.

## Gathers

A gather loads each lane from its own address: `base + index[i] * scale`, with the indexes in a vector register (VSIB addressing). The third operand is a mask: only lanes whose mask element has its top bit set are loaded; the instruction **clears the mask register** as it completes, so it must be set again before each gather.

```nasm
; da: dd 0, 10, 20, 30, 40, 50, 60, 70      gi: dd 0, 2, 4, 6, 1, 3, 5, 7
    vpcmpeqd ymm6, ymm6, ymm6           ; mask: all ones = load every lane
    vmovdqa ymm7, [gi]                  ; the indexes
    lea rsi, [da]
    vpgatherdd ymm8, [rsi + ymm7*4], ymm6
    ; ymm8 = {0, 20, 40, 60, 10, 30, 50, 70}, ymm6 = all zeros afterwards
```

The destination, index and mask registers must all be different: the CPU raises `#UD` (`SIGILL`) otherwise. NASM 3.01 assembles such a combination without complaint, so check it yourself. Gathers are convenient but often little faster than separate scalar loads, especially on AMD CPUs before Zen 4 and on Intel before Skylake. Use them for table lookups that cannot be done with shuffles, and measure ([[Instruction Performance Basics]]).

## Masked loads and stores

`vmaskmovps ymm0, ymm1(mask), [mem]` loads only the lanes whose mask top bit is set and zeroes the others; the masked-off lanes are not accessed, so they cannot fault. The store form `vmaskmovps [mem], ymm1(mask), ymm0` writes only selected lanes. They handle the leftover elements at the end of an array whose length is not a multiple of 8, without reading past the end. AVX2 adds `vpmaskmovd`/`vpmaskmovq` for integers.

## Frequency and power

Heavy 256-bit work can lower the clock frequency on some Intel CPUs (Haswell to Skylake server parts in particular), so a few 256-bit instructions in otherwise scalar code may slow it down. AMD Zen 2 and later run 256-bit operations at full width without a separate frequency drop. For short or occasional vector code, 128-bit VEX instructions are a safe choice.

## See also
- [[SSE and SSE2 Overview]], [[VZEROUPPER]]
- [[FMA Instructions]], [[AVX-512 Overview]]
- [[Shuffles and Unpacks]], [[SSE Integer Instructions]], [[Packed Floating-Point Arithmetic]]
- [[CPU Feature Detection]]
