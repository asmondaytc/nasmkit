---
tags: [instruction, group/sse-move]
---
# MOVDQU

Move 128 bits of integer data with no alignment requirement: load from or store to any address, or copy registers.

**Forms:** `movdqu xmm, xmm/m128` · `movdqu m128, xmm` · VEX: `vmovdqu xmm/ymm, xmm/ymm/m` and the store · AVX-512: `vmovdqu8/16/32/64` · **Extension:** SSE2 (VEX: AVX)

## Operation
```text
DEST[127:0] := SRC[127:0]           (any address)
(VEX.256: 32 bytes; VEX.128 zeroes bits 255:128)
```

## Flags
Not affected.

## Examples
```nasm
    movdqu xmm0, [rsi]          ; 16 bytes of a string, any alignment
    pcmpeqb xmm0, xmm1          ; compare with 16 copies of a character
    pmovmskb eax, xmm0
```

## Notes
- Same speed as [[MOVDQA]] on modern CPUs when the address is aligned; slower only when the access crosses a cache line.
- Reading 16 bytes from a string or buffer can read past its end. That is harmless inside the same page, but can fault at the end of a mapped region: see [[PMOVMSKB]] for the aligned-load technique that avoids it, and [[MOVUPS#Notes]].
- `lddqu` is an older alternative with the same result.

## See also
- [[MOVDQA]], [[MOVUPS]], [[MOVAPS]]
- [[SSE Data Movement]], [[SSE Integer Instructions]]
