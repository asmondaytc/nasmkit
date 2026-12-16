---
tags: [instruction, group/sse-integer]
aliases: [PADDB, PADDW, PADDQ, PSUBB, PSUBW, PSUBD, PSUBQ]
---
# PADDD

Add (`padd…`) or subtract (`psub…`) packed integers lane by lane, wrapping around on overflow: 16 bytes (`b`), 8 words (`w`), 4 dwords (`d`) or 2 qwords (`q`) per `xmm` register. Signed and unsigned give the same bits, so there is one instruction for both.

**Forms:** `paddd xmm1, xmm2/m128` and the same for `paddb/w/q`, `psubb/w/d/q` · VEX: `vpaddd xmm1, xmm2, xmm3/m128` · `vpaddd ymm1, ymm2, ymm3/m256` (AVX2) · **Extension:** SSE2 (VEX.256: AVX2)

## Operation
```text
paddd:  for i in 0..3:  xmm1.dword[i] := (xmm1.dword[i] + src.dword[i]) mod 2^32
psubd:  for i in 0..3:  xmm1.dword[i] := (xmm1.dword[i] - src.dword[i]) mod 2^32
(b: 16 lanes mod 2^8, w: 8 lanes mod 2^16, q: 2 lanes mod 2^64)
```

## Flags
Not affected: there is no carry or overflow flag per lane. Detect overflow by comparing, or use the saturating forms.

## Examples
Checked in gdb (`dd1: dd 0x7FFFFFFF, 1, -1, 100`, `dd2: dd 1, 2, 1, -200`):
```nasm
    movdqa xmm9, [dd1]
    paddd xmm9, [dd2]           ; {0x80000000, 3, 0, -100}
                                ; 0x7FFFFFFF + 1 wraps to -2147483648
```

Summing an array of 32-bit integers, 4 at a time (with AVX2, 8 at a time: see [[AVX and AVX2]]):
```nasm
    pxor xmm0, xmm0             ; 4 partial sums
    xor eax, eax
.loop:
    paddd xmm0, [rsi + rax*4]   ; rsi 16-byte aligned, count a multiple of 4
    add eax, 4
    cmp eax, ecx
    jb .loop
    pshufd xmm1, xmm0, 0x4E     ; horizontal sum: swap halves
    paddd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1     ; swap neighbours
    paddd xmm0, xmm1
    movd eax, xmm0              ; the total
```

Incrementing every lane: `pcmpeqd xmm1, xmm1` makes −1 in each lane, then `psubd xmm0, xmm1` adds 1, with no constant in memory.

## Notes
- **Saturating versions** for bytes and words: `paddsb/w`, `paddusb/w`, `psubsb/w`, `psubusb/w` clamp instead of wrapping. Tables of results are in [[SSE Integer Instructions#Wrapping and saturating arithmetic]].
- No saturating dword or qword adds exist before AVX-512.
- Legacy memory operands must be 16-byte aligned.
- `psubb xmm0, xmm0` gives zero, but `pxor` is the recognized zeroing idiom.

## See also
- [[SSE Integer Instructions]]
- [[PSHUFD]], [[PXOR]], [[PCMPEQB]]
- [[ADD]], [[SUB]] (general-purpose)
