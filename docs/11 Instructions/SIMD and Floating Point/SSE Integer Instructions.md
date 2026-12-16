---
tags: [instruction, simd, integer, family]
---
# SSE Integer Instructions

SSE2 turned the `xmm` registers into 128-bit integer vectors: 16 bytes, 8 words, 4 dwords or 2 qwords, processed in one instruction. The mnemonics start with `p` ("packed") and end with the element size: `paddb` adds bytes, `paddq` qwords. With AVX2 the same instructions (with a `v` prefix) work on 256-bit `ymm` registers ([[AVX and AVX2]]).

All legacy forms take `xmm, xmm/m128`, and a memory operand must be 16-byte aligned. Element sizes: **b** = 8 bits, **w** = 16, **d** = 32, **q** = 64.

## Arithmetic

| Instruction | Does per element | Sizes | Ext. |
|---|---|---|---|
| `paddb/w/d/q` | `a + b`, wrapping | b w d q | SSE2 · [[PADDD]] |
| `psubb/w/d/q` | `a - b`, wrapping | b w d q | SSE2 · [[PADDD]] |
| `paddsb/w` | `a + b`, **signed saturation** | b w | SSE2 |
| `paddusb/w` | `a + b`, **unsigned saturation** | b w | SSE2 |
| `psubsb/w` | `a - b`, signed saturation | b w | SSE2 |
| `psubusb/w` | `a - b`, unsigned saturation (floor at 0) | b w | SSE2 |
| `pmullw` | low 16 bits of `a * b` | w | SSE2 |
| `pmulhw` / `pmulhuw` | high 16 bits of signed / unsigned `a * b` | w | SSE2 |
| `pmulld` | low 32 bits of `a * b` | d | SSE4.1 |
| `pmuludq` | unsigned 32×32 → 64 of elements 0 and 2 | d → q | SSE2 |
| `pmuldq` | signed 32×32 → 64 of elements 0 and 2 | d → q | SSE4.1 |
| `pmaddwd` | `a0*b0 + a1*b1` of word pairs → dword | w → d | SSE2 |
| `pmaddubsw` | unsigned byte × signed byte, pairs added, saturated → word | b → w | SSSE3 |
| `pmulhrsw` | `(a * b + 0x4000) >> 15` (fixed-point Q15 multiply) | w | SSSE3 |
| `pavgb/w` | `(a + b + 1) >> 1`, unsigned | b w | SSE2 |
| `psadbw` | sum of the absolute differences `a - b` over each 8 bytes → two 16-bit sums | b | SSE2 · [[PSADBW]] |
| `pabsb/w/d` | absolute value | b w d | SSSE3 |
| `psignb/w/d` | `b < 0 ? -a : b == 0 ? 0 : a` | b w d | SSSE3 |
| `phaddw/d`, `phsubw/d`, `phaddsw` | horizontal add / subtract of adjacent pairs | w d | SSSE3 |
| `pminub`, `pmaxub`, `pminsw`, `pmaxsw` | minimum / maximum | ub sw | SSE2 · [[PMAXSD]] |
| `pminsb`, `pmaxsb`, `pminuw`, `pmaxuw`, `pminsd`, `pmaxsd`, `pminud`, `pmaxud` | minimum / maximum, other types | | SSE4.1 · [[PMAXSD]] |
| `phminposuw` | minimum unsigned word and its index | w | SSE4.1 |
| `mpsadbw` | multiple sums of absolute differences | b | SSE4.1 |

There is no packed integer divide, and no byte multiply.

### Wrapping and saturating arithmetic

Normal packed adds wrap around like the general-purpose [[ADD]] (but set no flags). Saturating adds clamp to the range of the type instead, which is what you want for pixels and audio samples: a bright pixel made brighter stays white instead of wrapping to black.

Byte lanes, checked with gdb. `a` and `b` are the same bytes read two ways:

| `a` (signed / unsigned) | `b` (signed / unsigned) | `paddb` | `paddsb` (signed) | `paddusb` (unsigned) | `psubusb` | `psubsb` | `pavgb` |
|---|---|---|---|---|---|---|---|
| 100 / 100 | 100 / 100 | −56 / 200 | **127** | 200 | 0 | 0 | 100 |
| 120 / 120 | 10 / 10 | −126 / 130 | **127** | 130 | 110 | 110 | 65 |
| −100 / 156 | −100 / 156 | 56 | **−128** | **255** | 0 | 0 | 156 |
| −128 / 128 | −1 / 255 | 127 | **−128** | **255** | **0** | −127 | 192 |
| −56 / 200 | 100 / 100 | 44 | 44 | **255** | 100 | −128 | 150 |
| −6 / 250 | 10 / 10 | 4 | 4 | **255** | 240 | −16 | 130 |
| 10 / 10 | 20 / 20 | 30 | 30 | 30 | **0** | −10 | 15 |

Bold entries are where saturation changed the result. The ranges:

| Type | Saturates to | Instructions |
|---|---|---|
| signed byte | −128 … 127 | `paddsb`, `psubsb`, `packsswb` |
| unsigned byte | 0 … 255 | `paddusb`, `psubusb`, `packuswb` |
| signed word | −32768 … 32767 | `paddsw`, `psubsw`, `packssdw` |
| unsigned word | 0 … 65535 | `paddusw`, `psubusw`, `packusdw` (SSE4.1) |

Word lanes (`w1: dw 30000, -30000, 1000, 5`, `w2: dw 10000, -10000, 1000, 7`):

```nasm
    movdqa xmm6, [w1]
    paddsw xmm6, [w2]           ; {32767, -32768, 2000, 12}     saturated
    movdqa xmm7, [w1]
    pmullw xmm7, [w2]           ; {-23808, -23808, 16960, 35}   low 16 bits of each product
    movdqa xmm8, [w1]
    pmulhw xmm8, [w2]           ; {4577, 4577, 15, 0}           high 16 bits (0x11E1 = 4577)
    movdqa xmm9, [w1]
    pmaddwd xmm9, [w2]          ; {600000000, 1000035, 0, 0}    30000*10000 + (-30000)(-10000)
```

`psubusb` is also a neat unsigned "greater than" building block: `a - b` saturates to 0 exactly when `a <= b`.

## Comparisons

| Instruction | Does per element | Ext. |
|---|---|---|
| `pcmpeqb/w/d` | `a == b` → all ones, else 0 | SSE2 · [[PCMPEQB]] |
| `pcmpeqq` | the same for qwords | SSE4.1 |
| `pcmpgtb/w/d` | **signed** `a > b` → all ones | SSE2 · [[PCMPEQB]] |
| `pcmpgtq` | signed qword `a > b` | SSE4.2 |
| `ptest` | ZF = (`a AND b` == 0), CF = (`NOT a AND b` == 0) | SSE4.1 |
| `pcmpistri`, `pcmpistrm`, `pcmpestri`, `pcmpestrm` | string compares (find any of a set, ranges, substrings) | SSE4.2 |
| `pmovmskb` | top bit of each byte → 16 bits of a general register | SSE2 · [[PMOVMSKB]] |

There is no unsigned compare and no "less than": swap operands for less-than; for unsigned, XOR both with `0x80…` first (flipping the sign bit maps unsigned order to signed order), or use `pminub` + `pcmpeqb` (`a == min(a, b)` means `a <= b`).

## Logic and shifts

| Instruction | Does | Ext. |
|---|---|---|
| `pand`, `por`, `pxor`, `pandn` | 128-bit bitwise logic | SSE2 · [[PXOR]] |
| `psllw/d/q` | shift each element left by `xmm/m128` (low 64 bits) or `imm8` | SSE2 |
| `psrlw/d/q` | logical right shift | SSE2 |
| `psraw/d` | arithmetic right shift (no `psraq` before AVX-512) | SSE2 |
| `pslldq`, `psrldq` | shift the **whole register** left / right by `imm8` **bytes** | SSE2 |
| `vpsllvd/q`, `vpsrlvd/q`, `vpsravd` | shift each element by its own count | AVX2 |

A count larger than the element width gives 0 (or all sign bits for `psra`), unlike general-purpose shifts, which mask the count ([[SHL]]).

## Packing, unpacking and widening

| Instruction | Does | Ext. |
|---|---|---|
| `packsswb` / `packssdw` | narrow words → bytes / dwords → words, signed saturation | SSE2 |
| `packuswb` | words → bytes, unsigned saturation | SSE2 |
| `packusdw` | dwords → words, unsigned saturation | SSE4.1 |
| `punpcklbw/wd/dq/qdq`, `punpckh…` | interleave low / high halves ([[Shuffles and Unpacks]]) | SSE2 |
| `pmovzxbw/bd/bq/wd/wq/dq` | zero-extend the low elements to wider ones | SSE4.1 |
| `pmovsxbw/…` | sign-extend | SSE4.1 |

```nasm
; b1: db 5, 200, 7, 0, 255, 1, 2, 3, ...    sb: db -5, 100, -128, 3, ...
    pmovzxbw xmm7, [b1]         ; words {5, 200, 7, 0, 255, 1, 2, 3}
    pmovsxbd xmm8, [sb]         ; dwords {-5, 100, -128, 3}
    pabsb xmm1, [sb]            ; {5, 100, -128, 3, ...}  |-128| does not fit: stays -128
; w1: dw 1, -2, 300, -400, 5, 6, 7, 8
    movdqa xmm9, [w1]
    packuswb xmm9, xmm9         ; {1, 0, 255, 0, 5, 6, 7, 8, (same again)}
```

## Shuffles

`pshufd`, `pshufb`, `pshuflw`, `pshufhw`, `palignr`, `pblendw`, `pblendvb`: see [[Shuffles and Unpacks]], [[PSHUFD]], [[PSHUFB]].

## Example - string scanning

The classic SSE2 integer application: compare 16 bytes against a value at once and find the first match with `pmovmskb` + `bsf`. [[PMOVMSKB]] has a complete `strlen` tested against the C library's on 260 128 strings. The SSE4.2 instruction `pcmpistri` does more of the work in one instruction:

```nasm
; nee: db "o", 0          hay: db "hello, world", 0
    movdqu xmm14, [nee]         ; the set of characters to look for
    pcmpistri xmm14, [hay], 0x00 ; imm 0: unsigned bytes, "equal any", first match
    ; ecx = 4: index of the first 'o' in hay (16 if none)
```

`pcmpistri` stops at a NUL in either operand. It is several micro-operations with a long latency on most CPUs, so it is usually no faster than the `pcmpeqb` loop, and it is harder to use correctly; prefer `pcmpeqb`/`pmovmskb` for simple searches.

## See also
- [[PADDD]], [[PCMPEQB]], [[PMOVMSKB]], [[PXOR]], [[PSHUFB]], [[PSHUFD]]
- [[MOVDQA]], [[MOVDQU]]
- [[AVX and AVX2]]: the same on 256 bits
- [[SSE and SSE2 Overview]]
