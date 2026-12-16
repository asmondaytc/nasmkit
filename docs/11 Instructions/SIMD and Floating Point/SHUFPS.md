---
tags: [instruction, group/sse-shuffle]
aliases: [SHUFPD]
---
# SHUFPS

Build a register of four floats from two sources: the two low lanes of the result come from the destination, the two high lanes from the source, each chosen by a 2-bit field of the immediate. `shufpd` does the same for two doubles with 1-bit fields.

**Forms:** `shufps xmm1, xmm2/m128, imm8` · `shufpd xmm1, xmm2/m128, imm8` · VEX: `vshufps xmm1, xmm2, xmm3/m128, imm8` (low lanes from `xmm2`, high from `xmm3`) · `ymm` per 128-bit half · **Extension:** SSE (`shufpd`: SSE2; VEX: AVX)

## Operation
```text
shufps xmm1, src, imm8:
    temp := xmm1
    xmm1[0] := temp[imm8[1:0]]
    xmm1[1] := temp[imm8[3:2]]
    xmm1[2] := src[imm8[5:4]]
    xmm1[3] := src[imm8[7:6]]

shufpd xmm1, src, imm8:
    xmm1[0] := temp[imm8[0]]
    xmm1[1] := src[imm8[1]]
```

Bit by bit, for `shufps xmm4, xmm5, 0x44` = `0b01_00_01_00`:

| Bits | 7–6 | 5–4 | 3–2 | 1–0 |
|---|---|---|---|---|
| Result lane | 3 | 2 | 1 | 0 |
| Taken from | source | source | destination | destination |
| Field | `01` → lane 1 | `00` → lane 0 | `01` → lane 1 | `00` → lane 0 |

## Flags
Not affected.

## Examples
Checked in gdb (`f1: dd 1.0, 2.0, 3.0, 4.0`, `f2: dd 5.0, 6.0, 7.0, 8.0`; `pd1: dq 1.0, 2.0`, `pd2: dq 3.0, 4.0`):
```nasm
    movaps xmm4, [f1]
    shufps xmm4, [f2], 0x44     ; {1, 2, 5, 6}   low halves of both
    movaps xmm5, [f1]
    shufps xmm5, [f2], 0xEE     ; {3, 4, 7, 8}   high halves of both
    movaps xmm6, [f1]
    shufps xmm6, xmm6, 0x1B     ; {4, 3, 2, 1}   same register: a full permute
    movapd xmm8, [pd1]
    shufpd xmm8, [pd2], 01b     ; {2, 3}         pd1[1], pd2[0]
```

With the same register as both operands, `shufps x, x, imm` is a general 4-lane permute like [[PSHUFD]] (but it cannot copy to a different register without a `movaps` first; the VEX form can: `vshufps xmm1, xmm0, xmm0, imm`). `shufps xmm1, xmm1, 0x55` broadcasts lane 1, as used in the horizontal sum ([[Packed Floating-Point Arithmetic#The horizontal sum idiom]]).

## Notes
- Remember the split: **low two results from the destination, high two from the source**. To take lanes from the source into the low half, swap the roles or add another shuffle.
- `unpcklps`/`unpckhps` and `movlhps`/`movhlps` cover the common interleave and half-move patterns more readably ([[Shuffles and Unpacks]]).
- 256-bit `vshufps ymm` applies the same immediate to each 128-bit half separately.

## See also
- [[PSHUFD]], [[PSHUFB]]
- [[Shuffles and Unpacks]]
- [[ADDPS]], [[Packed Floating-Point Arithmetic]]
