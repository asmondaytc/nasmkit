---
tags: [instruction, group/sse-logic]
aliases: [PAND, POR, PANDN]
---
# PXOR

Bitwise logic on 128-bit `xmm` registers in the integer domain: `pxor` (exclusive or), `pand` (and), `por` (or), `pandn` (**and not**: `(NOT dst) AND src`). With AVX2 they also work on 256-bit `ymm` registers.

**Forms:** `pxor xmm1, xmm2/m128` and the same for each mnemonic · VEX: `vpxor xmm1, xmm2, xmm3/m128` · `vpxor ymm1, ymm2, ymm3/m256` (AVX2) · AVX-512: `vpxord`, `vpxorq`, `vpandd`… · **Extension:** SSE2 (VEX.128: AVX; VEX.256: AVX2). The MMX forms with `mm` registers are obsolete.

## Operation
```text
pxor  xmm1, src:  xmm1 := xmm1 XOR src
pand  xmm1, src:  xmm1 := xmm1 AND src
por   xmm1, src:  xmm1 := xmm1 OR src
pandn xmm1, src:  xmm1 := (NOT xmm1) AND src         <- the destination is inverted
```

## Flags
Not affected.

## Examples
```nasm
    pxor xmm0, xmm0             ; all zeros (dependency-free idiom)
    pcmpeqd xmm1, xmm1          ; all ones (also recognized as an idiom)

    pand xmm0, [lowmask]        ; keep the low nibble of each byte (lowmask: times 16 db 0x0F)

    pxor xmm2, xmm3             ; difference bits: zero lanes where equal
    ptest xmm2, xmm2            ; SSE4.1: ZF = 1 if all 128 bits are zero
    jz .identical
```

Flip the sign bit of every byte, which turns unsigned order into signed order (needed because SSE has only signed `pcmpgtb`):
```nasm
    pxor xmm0, [bias80]         ; bias80: times 16 db 0x80
    pxor xmm1, [bias80]
    pcmpgtb xmm0, xmm1          ; now an unsigned a > b
```

## Notes
- `pxor xmm0, xmm0` and `pcmpeqd xmm0, xmm0` are the standard ways to make all-zero and all-ones registers without memory.
- `pandn` inverts its **first** operand: `pandn mask, data` keeps the data bits where the mask is 0. Remember to load the mask into the destination.
- These are identical in effect to [[XORPS]], `andps`… Integer code uses `p…`; the hex conversion in [[PSHUFB]] uses `pand` to mask nibbles.
- Legacy memory operands must be 16-byte aligned.
- `ptest` (SSE4.1) is a non-destructive AND test that sets ZF (and CF for the AND-NOT): checked, `ptest xmm15, xmm15` with zero sets ZF and CF.

## See also
- [[XORPS]]
- [[SSE Integer Instructions]]
- [[PCMPEQB]], [[PSHUFB]]
- [[XOR]] (general-purpose)
