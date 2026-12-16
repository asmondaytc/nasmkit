---
tags: [instruction, simd, family]
---
# Shuffles and Unpacks

Shuffles rearrange the elements inside registers: reverse them, broadcast one to all lanes, interleave two registers, pick bytes by a table. Most packed algorithms need a few: to line data up before arithmetic, for horizontal sums, for converting between layouts. The selection is usually a constant: an 8-bit immediate (`pshufd`, `shufps`) or a 16-byte table in memory (`pshufb`).

## The instructions

| Instruction | Operands | Does | Ext. |
|---|---|---|---|
| `pshufd` | `xmm, xmm/m128, imm8` | dword lanes: `dst[i] = src[imm8 bits 2i+1..2i]` | SSE2 · [[PSHUFD]] |
| `pshuflw` / `pshufhw` | `xmm, xmm/m128, imm8` | the same for the 4 low / 4 high words; the other half copied | SSE2 |
| `shufps` | `xmm, xmm/m128, imm8` | lanes 0–1 from `dst`, lanes 2–3 from `src`, each chosen by 2 bits | SSE · [[SHUFPS]] |
| `shufpd` | `xmm, xmm/m128, imm8` | lane 0 from `dst` (bit 0), lane 1 from `src` (bit 1) | SSE2 · [[SHUFPS]] |
| `pshufb` | `xmm, xmm/m128` | bytes: `dst[i] = idx[i] & 0x80 ? 0 : dst[idx[i] & 15]` | SSSE3 · [[PSHUFB]] |
| `unpcklps` / `unpckhps` | `xmm, xmm/m128` | interleave low / high 2 floats: `{a0, b0, a1, b1}` | SSE |
| `unpcklpd` / `unpckhpd` | `xmm, xmm/m128` | `{a0, b0}` / `{a1, b1}` | SSE2 |
| `punpcklbw/wd/dq/qdq` | `xmm, xmm/m128` | interleave the low halves, bytes / words / dwords / qwords | SSE2 |
| `punpckhbw/wd/dq/qdq` | `xmm, xmm/m128` | interleave the high halves | SSE2 |
| `palignr` | `xmm, xmm/m128, imm8` | `(dst:src) >> (imm8 * 8)`, low 16 bytes | SSSE3 |
| `pslldq` / `psrldq` | `xmm, imm8` | shift the whole register by bytes, filling zeros | SSE2 |
| `blendps`, `blendpd`, `pblendw` | `xmm, xmm/m128, imm8` | per lane: imm8 bit set → take `src` | SSE4.1 |
| `blendvps`, `blendvpd`, `pblendvb` | `xmm, xmm/m128, xmm0` | per lane: top bit of `xmm0` lane set → take `src` | SSE4.1 |
| `insertps` | `xmm, xmm/m32, imm8` | insert one float, zero chosen lanes ([[SSE Data Movement]]) | SSE4.1 |
| `movlhps`, `movhlps`, `movddup`, `movsldup`, `movshdup` | `xmm, xmm` | fixed half moves and duplications ([[SSE Data Movement]]) | SSE / SSE3 |
| `vpermilps` / `vpermilpd` | `xmm/ymm, xmm/ymm/m, imm8` or `…, xmm/ymm` | `pshufd`-style, per 128-bit lane, floats | AVX |
| `vperm2f128`, `vperm2i128` | `ymm, ymm, ymm/m256, imm8` | choose 128-bit halves from two sources | AVX / AVX2 |
| `vpermq`, `vpermpd` | `ymm, ymm/m256, imm8` | any qword to any position across the full `ymm` | AVX2 |
| `vpermd`, `vpermps` | `ymm, ymm(index), ymm/m256` | any dword to any position, indexes in a register | AVX2 |
| `vpblendd` | `xmm/ymm, …, imm8` | blend dwords by imm8 | AVX2 |
| `vpbroadcastb/w/d/q`, `vbroadcastss/sd` | `xmm/ymm, xmm/m` | one element to all lanes | AVX2 / AVX |

The 256-bit AVX forms of the 128-bit shuffles (`vpshufd ymm`, `vshufps ymm`, `vpshufb ymm`, `vunpcklps ymm`, `vpalignr ymm`) work **within each 128-bit half separately**; only `vperm2f128`, `vpermq`, `vpermd` and the broadcasts cross between halves. See [[AVX and AVX2]].

## The 2-bit selector immediate

`pshufd`, `shufps`, `pshuflw`, `pshufhw` and `vpermq` all use the same scheme: the 8-bit immediate is four 2-bit fields, one per destination lane, lane 0 in the lowest bits. Each field is the number (0–3) of the source lane to copy.

```text
imm8 =   b7 b6 | b5 b4 | b3 b2 | b1 b0
          lane3   lane2   lane1   lane0    <- destination lane
         (each field = number of the source lane)
```

Write the immediate in binary or with the fields in base 4, highest lane first: `0x1B` = `00 01 10 11` = `0b00_01_10_11` reverses (lane 3 gets source 0, … lane 0 gets source 3). Common values:

| imm8 | Binary | Fields (lane 3..0) | `pshufd` result from `{a, b, c, d}` | Name |
|---|---|---|---|---|
| `0xE4` | `11 10 01 00` | 3 2 1 0 | `{a, b, c, d}` | identity |
| `0x1B` | `00 01 10 11` | 0 1 2 3 | `{d, c, b, a}` | reverse |
| `0x00` | `00 00 00 00` | 0 0 0 0 | `{a, a, a, a}` | broadcast lane 0 |
| `0x55` | `01 01 01 01` | 1 1 1 1 | `{b, b, b, b}` | broadcast lane 1 |
| `0xAA` | `10 10 10 10` | 2 2 2 2 | `{c, c, c, c}` | broadcast lane 2 |
| `0xFF` | `11 11 11 11` | 3 3 3 3 | `{d, d, d, d}` | broadcast lane 3 |
| `0x4E` | `01 00 11 10` | 1 0 3 2 | `{c, d, a, b}` | swap 64-bit halves |
| `0xB1` | `10 11 00 01` | 2 3 0 1 | `{b, a, d, c}` | swap neighbours |
| `0xEE` | `11 10 11 10` | 3 2 3 2 | `{c, d, c, d}` | high half twice |
| `0x44` | `01 00 01 00` | 1 0 1 0 | `{a, b, a, b}` | low half twice |

(Lists are written lane 0 first, as gdb prints them.) For `shufps` the same fields apply, but the two low fields choose from the destination and the two high fields from the source; see [[SHUFPS]].

Checked with gdb on this machine:

```nasm
; d: dd 10, 11, 12, 13      f1: dd 1.0, 2.0, 3.0, 4.0      f2: dd 5.0, 6.0, 7.0, 8.0
    pshufd xmm0, [d], 0x1B      ; {13, 12, 11, 10}
    pshufd xmm1, [d], 0x00      ; {10, 10, 10, 10}
    pshufd xmm2, [d], 0x4E      ; {12, 13, 10, 11}
    pshufd xmm3, [d], 0xB1      ; {11, 10, 13, 12}
    movaps xmm4, [f1]
    shufps xmm4, [f2], 0x44     ; {1, 2, 5, 6}   f1[0], f1[1], f2[0], f2[1]
    movaps xmm5, [f1]
    shufps xmm5, [f2], 0xEE     ; {3, 4, 7, 8}   f1[2], f1[3], f2[2], f2[3]
    movaps xmm9, [f1]
    unpcklps xmm9, [f2]         ; {1, 5, 2, 6}
    movaps xmm10, [f1]
    unpckhps xmm10, [f2]        ; {3, 7, 4, 8}
    movaps xmm15, [f1]
    blendps xmm15, [f2], 0101b  ; {5, 2, 7, 4}   bits 0 and 2 set: lanes 0, 2 from f2
```

NASM accepts underscores in numbers, so `0b00_01_10_11` is a readable way to write a selector ([[Numbers Characters and Strings]]).

## pshufb - shuffling bytes with a table

`pshufb` uses a second register (or memory) as 16 byte indexes: each destination byte is the source byte the index names, or zero when the index has its top bit set. It is a 16-entry table lookup, useful for byte reversal, gathering fields, nibble-to-hex conversion and much more. See [[PSHUFB]].

```nasm
; by:  db 0, 1, 2, ..., 15
; rev: db 15, 14, ..., 0
; zm:  db 0x80, 0, 0x80, 1,  0x80, 2, 0x80, 3,  0x80 x 8
    movdqa xmm7, [by]
    pshufb xmm7, [rev]          ; {15, 14, ..., 0}  reversed
    movdqa xmm8, [by]
    pshufb xmm8, [zm]           ; {0, 0, 0, 1, 0, 2, 0, 3, 0, ...}  bytes widened to words
```

## Unpacks - interleaving

`unpcklps a, b` produces `{a0, b0, a1, b1}`; `unpckhps` the same from the high halves. The integer versions do the same at every size. Two common uses:

- **Widening.** Interleaving with a zero register zero-extends: `pxor xmm1, xmm1` then `punpcklbw xmm0, xmm1` turns the low 8 bytes into 8 words. (SSE4.1 `pmovzxbw` does it in one instruction.) For sign extension interleave with a register of sign masks (`pcmpgtb` against zero).
- **Transposing.** Two rounds of `unpcklps`/`unpckhps` plus `movlhps`/`movhlps` transpose a 4×4 float matrix (structure-of-arrays ↔ array-of-structures).

## palignr - a byte-wise funnel shift

`palignr dst, src, n` concatenates `dst` (high) and `src` (low) into 32 bytes, shifts right by `n` bytes and keeps the low 16. It extracts an unaligned 16-byte window from two aligned loads:

```nasm
; by: db 0..15        b2: db 16..31
    movdqa xmm11, [b2]
    palignr xmm11, [by], 4      ; {4, 5, ..., 15, 16, 17, 18, 19}
```

## Choosing a shuffle

| Want | Use |
|---|---|
| Rearrange 4 dwords/floats of one register | `pshufd` (copy-and-shuffle in one instruction) |
| Combine 2 lanes from each of two float registers | `shufps` |
| Any byte permutation, or table lookup | `pshufb` |
| Interleave two registers | `unpckl…` / `unpckh…` / `punpck…` |
| Move a 64-bit half | `movhlps`, `movlhps`, `unpckhpd` |
| Broadcast one element | `pshufd` with `0x00`/`0x55`/…, or `vbroadcastss`/`vpbroadcastd` |
| Shift by bytes | `pslldq`, `psrldq`, `palignr` |
| Across 128-bit halves of `ymm` | `vperm2f128`, `vpermq`, `vpermd` |

Most shuffles run on one or two execution ports on current CPUs, so a loop with many shuffles can be limited by them; prefer data layouts that need few.

## See also
- [[PSHUFD]], [[SHUFPS]], [[PSHUFB]]
- [[SSE Data Movement]], [[Packed Floating-Point Arithmetic#The horizontal sum idiom]]
- [[AVX and AVX2]]
- [[SSE Integer Instructions]]
