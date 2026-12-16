---
tags: [instruction, group/sse-shuffle]
---
# PSHUFB

Shuffle bytes by a table: each byte of the second operand is an index that selects a byte of the first, or zeroes it. It does any permutation of 16 bytes in one instruction, and doubles as a 16-entry parallel table lookup.

**Forms:** `pshufb xmm1, xmm2/m128` · VEX: `vpshufb xmm1, xmm2, xmm3/m128` · `vpshufb ymm1, ymm2, ymm3/m256` (AVX2: per 128-bit half) · **Extension:** SSSE3 (VEX.256: AVX2)

## Operation
```text
temp := xmm1
for i in 0..15:
    idx := src.byte[i]
    if idx[7] = 1:  xmm1.byte[i] := 0
    else:           xmm1.byte[i] := temp.byte[idx & 0x0F]
```
The first operand is the data (and the destination); the second is the index table (control mask). Bits 6..4 of an index are ignored.

AVX2 `vpshufb ymm`: each 128-bit half shuffles independently, indexes 0–15 selecting within the same half.

## Flags
Not affected.

## Examples
Checked in gdb (`by: db 0..15`, `rev: db 15..0`):
```nasm
    movdqa xmm7, [by]
    pshufb xmm7, [rev]          ; {15, 14, ..., 0}: byte reversal
    pxor xmm12, xmm12
    pshufb xmm11, xmm12         ; all indexes 0: broadcast byte 0 to all 16 bytes
```

### Table lookup: a value as 16 hex digits

Here the data operand is the table (the 16 characters `0`–`f`) and the index operand holds 16 nibbles:

```nasm
; hex.asm - format a 64-bit value as 16 hex digits with pshufb
%include "io.inc"

section .rodata
align 16
hexdigits: db "0123456789abcdef"           ; the lookup table: index = nibble
lowmask:   times 16 db 0x0F
bswap8:    db 7, 6, 5, 4, 3, 2, 1, 0, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80
value:     dq 0x0123456789ABCDEF

section .bss
alignb 16
out:    resb 16

section .text
global _start
_start:
    movq xmm0, [value]              ; 8 bytes, little-endian: EF CD AB 89 ...
    pshufb xmm0, [bswap8]           ; reverse them: 01 23 45 67 89 AB CD EF, rest 0
    movdqa xmm1, xmm0
    psrlw xmm1, 4                   ; high nibbles moved down (per 16-bit word)
    pand xmm1, [lowmask]            ; xmm1 = high nibble of each byte
    pand xmm0, [lowmask]            ; xmm0 = low nibble of each byte
    punpcklbw xmm1, xmm0            ; interleave: high, low, high, low ... (16 nibbles)
    movdqa xmm2, [hexdigits]
    pshufb xmm2, xmm1               ; table lookup: each nibble -> its ASCII digit
    movdqa [out], xmm2
    sys_write STDOUT, out, 16
    print_nl
    sys_exit 0
```
```text
0123456789abcdef
```

- The first `pshufb` reverses the 8 bytes (x86 is little-endian, so the lowest byte comes first in memory but should be printed last); index `0x80` zeroes the unused upper half.
- `psrlw` + `pand` split every byte into its high and low nibble; `punpcklbw` interleaves them into 16 nibbles, high first.
- The second `pshufb` replaces each nibble value 0–15 with the character at that position of `hexdigits`.

## Notes
- **The index operand is the second one.** `pshufb data, indexes`. To look up a table, load the table into the destination and use the values as indexes, as above. The destination is overwritten, so copy the table first if you need it again.
- An index with the top bit set gives 0: use `0x80` (or `-1`) for "zero this byte". Values 0x10–0x7F wrap to 0–15, not to zero.
- The legacy memory operand must be 16-byte aligned; it is easiest to keep index tables in `.rodata` with `align 16`.
- Common tables: byte reversal (`bswap` for 16 bytes, or for each dword: `3,2,1,0, 7,6,5,4, …`), broadcasting byte 0 (all zeros), zero-extending bytes to words (`0, 0x80, 1, 0x80, …`), and 4-bit lookups for popcount (`popcount of 0..15` table, used on each nibble).
- AVX-512 VBMI adds `vpermb`, a full-width byte permute across 64 bytes; AVX2 has no cross-lane byte shuffle.

## See also
- [[PSHUFD]], [[SHUFPS]]
- [[Shuffles and Unpacks]]
- [[PCMPEQB]], [[SSE Integer Instructions]]
- [[BSWAP]]: byte reversal of a general-purpose register
