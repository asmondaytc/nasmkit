---
tags: [instruction, group/sse-shuffle]
---
# PSHUFD

Copy and rearrange the four dwords of a register: each destination dword is any one of the source dwords, chosen by a 2-bit field of the immediate. It can reverse, rotate, broadcast or swap, and copies at the same time (source and destination may differ).

**Forms:** `pshufd xmm1, xmm2/m128, imm8` · VEX: `vpshufd xmm1, xmm2/m128, imm8` · `vpshufd ymm1, ymm2/m256, imm8` (AVX2: each 128-bit half with the same imm8) · **Extension:** SSE2

## Operation
```text
xmm1.dword[0] := src.dword[imm8[1:0]]
xmm1.dword[1] := src.dword[imm8[3:2]]
xmm1.dword[2] := src.dword[imm8[5:4]]
xmm1.dword[3] := src.dword[imm8[7:6]]
```

The immediate bit by bit, for `0x1B` = `0b00_01_10_11`:

| Bits | 7–6 | 5–4 | 3–2 | 1–0 |
|---|---|---|---|---|
| Destination lane | 3 | 2 | 1 | 0 |
| Field value | `00` = 0 | `01` = 1 | `10` = 2 | `11` = 3 |
| Result | `src[0]` | `src[1]` | `src[2]` | `src[3]` |

So `0x1B` reverses. Reading the immediate in base 4 from the left gives the source lanes for destination lanes 3, 2, 1, 0.

## Flags
Not affected.

## Examples
Checked in gdb (`d: dd 10, 11, 12, 13`):
```nasm
    pshufd xmm0, [d], 0x1B      ; {13, 12, 11, 10}   reverse
    pshufd xmm1, [d], 0x00      ; {10, 10, 10, 10}   broadcast lane 0
    pshufd xmm2, [d], 0x4E      ; {12, 13, 10, 11}   swap 64-bit halves
    pshufd xmm3, [d], 0xB1      ; {11, 10, 13, 12}   swap neighbours
```

Horizontal sum of four dwords (used in [[PADDD]] and [[AVX and AVX2]]):
```nasm
    pshufd xmm1, xmm0, 0x4E
    paddd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    paddd xmm0, xmm1            ; every lane holds the total
```

Broadcast a 32-bit value from a general register:
```nasm
    movd xmm0, eax
    pshufd xmm0, xmm0, 0        ; {eax, eax, eax, eax}
```

## Notes
- `pshufd` works for floats too (it moves bits); it is a convenient copy-and-shuffle where `shufps` would need a separate copy. Some CPUs add a cycle of bypass delay when its result feeds a float instruction.
- `pshuflw`/`pshufhw` shuffle the four low / high **words** with the same kind of immediate, copying the other half unchanged.
- `vpermq` (AVX2) uses the same immediate format for the four qwords of a `ymm` register, across halves.
- The full table of common immediates is in [[Shuffles and Unpacks#The 2-bit selector immediate]].

## See also
- [[SHUFPS]], [[PSHUFB]]
- [[Shuffles and Unpacks]]
- [[PADDD]]
