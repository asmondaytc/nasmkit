---
tags: [instruction, simd, overview]
---
# SSE and SSE2 Overview

SSE ("Streaming SIMD Extensions") is the part of x86-64 that does floating-point arithmetic and SIMD (single instruction, multiple data) work. Every x86-64 CPU has SSE and SSE2, so on x86-64 Linux they replace the old [[x87 FPU]] for `float` and `double`: C compilers use them, and the System V ABI passes floating-point arguments in their registers. This note covers the registers, the control register MXCSR, the naming scheme, the two encodings (legacy SSE and VEX), and alignment. The instruction families are in their own notes, listed at the end.

## The registers

| Register | Width | Exists with | Notes |
|---|---|---|---|
| `xmm0`–`xmm15` | 128 bits | SSE (always on x86-64) | the low half of `ymm0`–`ymm15` |
| `ymm0`–`ymm15` | 256 bits | AVX | the low half of `zmm0`–`zmm15`. See [[AVX and AVX2]]. |
| `zmm0`–`zmm31`, `xmm16`–`xmm31` | 512 bits | AVX-512 | not on this machine. See [[AVX-512 Overview]]. |
| `k0`–`k7` | 64 bits | AVX-512 | mask registers |
| `mxcsr` | 32 bits | SSE | rounding mode, exception masks and flags |

An `xmm` register holds 128 bits, which an instruction views as one of these:

| View | Lanes | Instructions with this suffix |
|---|---|---|
| 4 × `float` (32-bit IEEE single) | 4 | `…ps` packed single, `…ss` scalar single |
| 2 × `double` (64-bit IEEE double) | 2 | `…pd` packed double, `…sd` scalar double |
| 16 × byte, 8 × word, 4 × dword, 2 × qword integers | 16/8/4/2 | `p…b`, `p…w`, `p…d`, `p…q` (`paddb`, `paddw`…) |
| one 128-bit value | 1 | `movdqa`, `pxor`, `pslldq` |

The register does not remember what it holds: `addps` treats it as four floats and `paddd` as four integers, whatever was put there. Mixing domains is legal (and `xorps` on integer data is common), but on some CPUs moving a value between the integer and floating-point units costs a cycle or two of "bypass delay". See [[Instruction Performance Basics]].

gdb shows every view: `p $xmm0` prints them all, `p $xmm0.v2_double`, `p $xmm0.v4_float`, `p $xmm0.v4_int32`, `p/x $xmm0.v16_int8` pick one. See [[Debugging with edb and gdb]].

## Scalar and packed

The last two letters of a floating-point mnemonic say what it works on:

| Suffix | Meaning | Example | Does |
|---|---|---|---|
| `ss` | scalar single | `addss xmm0, xmm1` | lane 0 only (bits 31..0); bits 127..32 of `xmm0` kept |
| `sd` | scalar double | `addsd xmm0, xmm1` | lane 0 only (bits 63..0); bits 127..64 of `xmm0` kept |
| `ps` | packed single | `addps xmm0, xmm1` | all 4 floats, lane by lane |
| `pd` | packed double | `addpd xmm0, xmm1` | both doubles, lane by lane |

Scalar instructions are the ordinary way to do `double` arithmetic: see [[Scalar Floating-Point Arithmetic]] and [[Doubles and SSE Registers]]. Packed instructions do 2 or 4 operations for the price of one: see [[Packed Floating-Point Arithmetic]]. Integer SIMD is in [[SSE Integer Instructions]].

## The instruction-set generations

| Extension | Year | Adds (main items) |
|---|---|---|
| SSE | 1999 | `xmm` registers, packed/scalar **single**, MXCSR, `movaps`, `shufps` |
| SSE2 | 2001 | packed/scalar **double**, 128-bit integer SIMD (`paddd`, `pcmpeqb`, `pmovmskb`), conversions |
| SSE3 | 2004 | `haddps`, `addsubps`, `movddup`, `lddqu` |
| SSSE3 | 2006 | `pshufb`, `palignr`, `pabsb`, `phaddd`, `pmulhrsw` |
| SSE4.1 | 2007 | `roundsd`, `blendvps`, `pmulld`, `pminud`, `pmovzxbw`, `ptest`, `pinsrd`, `dpps` |
| SSE4.2 | 2008 | `pcmpistri` and friends (string compares), `pcmpgtq`; `crc32` ([[CRC32]]) |
| AVX | 2011 | VEX encoding, 3 operands, 256-bit `ymm` floating point |
| FMA | 2013 | fused multiply-add: see [[FMA Instructions]] |
| AVX2 | 2013 | 256-bit integer SIMD, gathers, `vpermq`/`vpermd` |
| AVX-512 | 2016+ | `zmm`, 32 registers, mask registers, EVEX |

x86-64 guarantees SSE and SSE2 only. Anything newer should be checked with `cpuid` before use if the program may run elsewhere: see [[CPU Feature Detection]]. This machine (Ryzen 5 5600X, Zen 3) has everything up to AVX2, FMA and F16C, and no AVX-512. On a CPU without the extension, the instruction raises `SIGILL` ("Illegal instruction").

## Calling convention

System V AMD64, which Linux uses (see [[Registers and Calling Conventions]]):

- The first 8 `float`/`double` arguments go in `xmm0`–`xmm7`, counted separately from integer arguments. The rest go on the stack.
- A `float` or `double` result comes back in `xmm0` (a `struct` of two doubles in `xmm0` and `xmm1`).
- **All 16 `xmm` registers (and all `ymm` upper halves) are caller-saved.** Any C call may destroy all of them.
- For a variadic function (`printf`), `al` holds the number of vector registers used for arguments (an upper bound, 0–8).
- `long double` goes on the stack in 16 bytes; see [[x87 FPU]].
- MXCSR's control bits (rounding, masks, FTZ/DAZ) are callee-saved: a function that changes them must restore them. The status flags are not.
- Before calling code that may use legacy SSE, upper `ymm` halves should be zeroed with [[VZEROUPPER]].

nasmkit's [[ccallf]] does the argument part for you: it puts its double arguments in `xmm0`… in order and sets `al`. See [[Recipe - Call Any C Function]].

## MXCSR - the SSE control and status register

| Bits | Name | Meaning | Default |
|---|---|---|---|
| 0 | IE | invalid operation happened (0/0, sqrt(-1), NaN compare with `comisd`) | 0 |
| 1 | DE | denormal operand seen | 0 |
| 2 | ZE | divide by zero happened | 0 |
| 3 | OE | overflow happened | 0 |
| 4 | UE | underflow happened | 0 |
| 5 | PE | precision (inexact result) happened | 0 |
| 6 | DAZ | denormals are zero: treat denormal **inputs** as 0 | 0 |
| 7–12 | IM DM ZM OM UM PM | exception masks, one per flag above; 1 = masked (no signal) | all 1 |
| 13–14 | RC | rounding control: 00 nearest-even, 01 down (−∞), 10 up (+∞), 11 toward zero | 00 |
| 15 | FTZ | flush to zero: replace denormal **results** with 0 | 0 |

The Linux default is `0x1F80`: all six exceptions masked, round to nearest, FTZ and DAZ off. Bits 0–5 are **sticky** flags: an operation sets them and nothing clears them until you load MXCSR. With an exception masked (the default), the CPU produces the IEEE default result (infinity, NaN, a rounded value) and carries on. Unmask one and the operation raises `SIGFPE` instead.

Two instructions access it, both with a 32-bit memory operand only:

| Instruction | Does |
|---|---|
| `stmxcsr [m32]` | store MXCSR to memory |
| `ldmxcsr [m32]` | load MXCSR from memory (reserved bits must be 0, or `#GP`) |
| `vstmxcsr`, `vldmxcsr` | the VEX forms; same thing |

Read, change, restore. This program tries each rounding mode on `cvtsd2si`, which converts using the current mode (`cvttsd2si` always truncates), and then shows the sticky divide-by-zero flag:

```nasm
; mxcsr.asm - read MXCSR, change the rounding mode, see the effect
%include "ccall.inc"
extern printf

section .rodata
cstr fmt_csr, "MXCSR = 0x%04x", 10
cstr fmt_cvt, "RC=%d  cvtsd2si(2.5)=%ld  cvtsd2si(-2.5)=%ld  cvtsd2si(2.7)=%ld", 10
cstr fmt_flags, "after 1.0/0.0: MXCSR = 0x%04x (ZE flag = bit 2)", 10
half:   dq 2.5
mhalf:  dq -2.5
twop7:  dq 2.7

section .bss
csr:    resd 1
saved:  resd 1

section .text
global main
cfunc main
    stmxcsr [csr]                   ; store MXCSR to memory (32 bits)
    mov eax, [csr]                  ; 32 bits: the upper half of rax becomes 0
    mov [saved], eax
    ccall printf, fmt_csr, rax

    xor r12d, r12d                  ; r12 = rounding control 0..3
.next_mode:
    mov eax, [saved]
    and eax, ~(3 << 13)             ; clear RC (bits 13-14)
    mov ecx, r12d
    shl ecx, 13
    or eax, ecx
    mov [csr], eax
    ldmxcsr [csr]                   ; load the new MXCSR
    cvtsd2si r13, [half]
    cvtsd2si r14, [mhalf]
    cvtsd2si r15, [twop7]
    ldmxcsr [saved]                 ; restore before calling C
    ccall printf, fmt_cvt, r12, r13, r14, r15
    inc r12d
    cmp r12d, 4
    jb .next_mode

    ; exception flags are sticky: divide by zero sets ZE (bit 2)
    mov rax, __?float64?__(1.0)
    movq xmm0, rax
    xorpd xmm1, xmm1
    divsd xmm0, xmm1                ; masked: result is +inf, no signal
    stmxcsr [csr]
    mov eax, [csr]
    ccall printf, fmt_flags, rax
    xor eax, eax
cret
```
```text
MXCSR = 0x1f80
RC=0  cvtsd2si(2.5)=2  cvtsd2si(-2.5)=-2  cvtsd2si(2.7)=3
RC=1  cvtsd2si(2.5)=2  cvtsd2si(-2.5)=-3  cvtsd2si(2.7)=2
RC=2  cvtsd2si(2.5)=3  cvtsd2si(-2.5)=-2  cvtsd2si(2.7)=3
RC=3  cvtsd2si(2.5)=2  cvtsd2si(-2.5)=-2  cvtsd2si(2.7)=2
after 1.0/0.0: MXCSR = 0x1f84 (ZE flag = bit 2)
```

- RC=0 rounds ties to even: 2.5 → 2, -2.5 → -2, 3.5 would give 4.
- RC=1 rounds toward −∞ (floor), RC=2 toward +∞ (ceil), RC=3 toward zero (truncate).
- The program restores MXCSR before every `printf`: C code assumes round-to-nearest.
- `stmxcsr [csr]` uses a `resd 1` variable: MXCSR is 32 bits. `printf` gets it in `rax`, loaded with `mov eax, [csr]` (4 bytes; writing `eax` clears the upper half of `rax`). Passing `qword [csr]` would read 4 bytes past the variable, which [[nklint]] reports.

For one rounding operation in a specific mode, [[ROUNDSD]] takes the mode as an immediate and is simpler than changing MXCSR. FTZ and DAZ are shown in [[Scalar Floating-Point Arithmetic#Denormals, FTZ and DAZ]].

## Two encodings - legacy SSE and VEX

Since AVX, almost every SSE instruction exists twice:

| | Legacy SSE | VEX (AVX) |
|---|---|---|
| Spelling | `addps xmm0, xmm1` | `vaddps xmm0, xmm1, xmm2` |
| Operands | 2: destination is also the first source | 3: destination separate (non-destructive) |
| Bits above 127 of the destination `ymm` | **kept unchanged** | **zeroed** (for the `xmm` form) |
| Memory operands of arithmetic instructions | must be 16-byte aligned | may be unaligned |
| Registers | `xmm0`–`xmm15` | `xmm`/`ymm` 0–15 |
| Requires | SSE… | AVX |

Checked on this machine with gdb, after setting all 256 bits of `ymm0` and `ymm1`:

```nasm
    vpcmpeqd ymm0, ymm0, ymm0      ; all 256 bits set
    vpcmpeqd ymm1, ymm1, ymm1
    xorps xmm2, xmm2
    addps xmm0, xmm2               ; legacy SSE: bits 255..128 untouched
    vaddps xmm1, xmm1, xmm2        ; VEX.128: bits 255..128 zeroed
```
```text
(gdb) p/x $ymm0.v4_int64
$1 = {0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff}
(gdb) p/x $ymm1.v4_int64
$2 = {0xffffffffffffffff, 0xffffffffffffffff, 0x0, 0x0}
```

The "kept unchanged" rule is why mixing the two encodings can be slow: the CPU must track and merge the upper halves. On Intel CPUs from Sandy Bridge to Broadwell a legacy SSE instruction after 256-bit AVX code, with dirty upper halves, costs a state transition of tens of cycles; on Skylake and later each such instruction gets a false dependency on the full register. AMD Zen CPUs handle it much more cheaply: on this Zen 3 a loop of legacy `addps` ran at the same speed with dirty and with clean upper halves. The rule is the same everywhere: **after using `ymm` registers, execute [[VZEROUPPER]] before legacy SSE code or a call to C.** Within your own code, pick one encoding: all VEX if the CPU has AVX.

A scalar VEX instruction such as `vaddsd xmm0, xmm1, xmm2` computes lane 0 from `xmm1` and `xmm2`, copies bits 127..64 from `xmm1` and zeroes bits 255..128. `vaddsd xmm0, xmm0, xmm1` is the 3-operand spelling of `addsd xmm0, xmm1`.

## Alignment

A 16-byte memory operand of a legacy SSE instruction must be 16-byte aligned, except for the explicitly unaligned loads and stores. Scalar operands (`movsd`, `addsd xmm0, [x]`, 8 bytes) have no alignment rule.

| Must be aligned (16 for `xmm`, 32 for `ymm`, 64 for `zmm`) | May be unaligned |
|---|---|
| [[MOVAPS]], `movapd`, [[MOVDQA]], `movntps`, `movntdq`, `movntdqa` and their `v` forms | [[MOVUPS]], `movupd`, [[MOVDQU]], `lddqu` and their `v` forms |
| memory operand of any legacy SSE packed instruction: `addps xmm0, [x]`, `pxor xmm0, [x]`, `pshufb xmm0, [x]` | memory operand of any VEX/EVEX instruction except the aligned moves: `vaddps xmm0, xmm0, [x]` |
| | scalar and partial loads: `movsd`, `movss`, `movq`, `movd`, `movhps`, `pinsrd` |
| | `pcmpistri`/`pcmpestri` and friends |

A misaligned access to the left column raises a general protection fault, which Linux delivers as `SIGSEGV` (not `SIGBUS`). [[MOVAPS]] shows it happening. Align data with `align 16` in `.data`/`.rodata` and `alignb 16` in `.bss` ([[Structures and Alignment]]), and remember that C functions may use `movaps` on the stack: an unaligned `rsp` at a `call` crashes inside `printf` for this reason ([[Stack Alignment]]).

On modern CPUs `movups` on data that happens to be aligned is as fast as `movaps`, so the unaligned forms are a safe default when you cannot guarantee alignment. Accesses that cross a 64-byte cache line are slower, and ones that cross a page boundary may fault if the next page is unmapped: see [[PMOVMSKB]] for how an aligned scanning loop avoids that.

## The instruction families

| Note | Covers |
|---|---|
| [[SSE Data Movement]] | loads, stores, register moves, inserts and extracts |
| [[Scalar Floating-Point Arithmetic]] | `addsd`, `mulsd`, `sqrtsd`… and IEEE special values |
| [[Packed Floating-Point Arithmetic]] | `addps`, `mulpd`, horizontal adds, blends, approximations |
| [[Floating-Point Comparisons]] | `comisd`, `ucomisd`, `cmpsd`/`cmpps` masks, branching |
| [[Conversion Instructions]] | int ↔ double ↔ float, rounding |
| [[SSE Integer Instructions]] | packed integer add, multiply, compare, shift, saturate |
| [[Shuffles and Unpacks]] | rearranging lanes: `pshufd`, `shufps`, `pshufb`, `unpcklps` |
| [[AVX and AVX2]] | VEX, `ymm`, broadcasts, permutes, gathers |
| [[FMA Instructions]] | fused multiply-add |
| [[AVX-512 Overview]] | `zmm`, masks, EVEX (reference only here) |
| [[x87 FPU]] | the legacy stack-based floating-point unit |

## See also
- [[Doubles and SSE Registers]]: the practical introduction for nasmkit programs
- [[ccallf]]: passing doubles to C
- [[x86-64 Instruction Set]]
- [[CPU Feature Detection]]
- [[Floating-point Constants]]: writing `1.5`, `__?Infinity?__` and hex floats in NASM
- [[VZEROUPPER]], [[MOVAPS]], [[MOVSD]]
