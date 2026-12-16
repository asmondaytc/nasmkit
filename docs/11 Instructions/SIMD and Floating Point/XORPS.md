---
tags: [instruction, group/sse-logic]
aliases: [XORPD, ANDPS, ANDPD, ORPS, ORPD, ANDNPS, ANDNPD]
---
# XORPS

Bitwise logic on all 128 bits of `xmm` registers, in the floating-point domain: `xorps`/`xorpd` (exclusive or), `andps`/`andpd` (and), `orps`/`orpd` (or), `andnps`/`andnpd` (**and not**: `(NOT dst) AND src`). They are how floating-point code zeroes registers, flips or clears sign bits and applies compare masks.

**Forms:** `xorps xmm1, xmm2/m128` and the same for every mnemonic · VEX: `vxorps xmm1, xmm2, xmm3/m128` · `vxorps ymm1, ymm2, ymm3/m256` · **Extension:** SSE (`…pd`: SSE2; VEX: AVX)

## Operation
```text
xorps  xmm1, src:  xmm1 := xmm1 XOR src
andps  xmm1, src:  xmm1 := xmm1 AND src
orps   xmm1, src:  xmm1 := xmm1 OR src
andnps xmm1, src:  xmm1 := (NOT xmm1) AND src        <- the DESTINATION is inverted
(…pd: the same bits; legacy memory operands must be 16-byte aligned)
```

## Flags
Not affected. No floating-point exceptions: these are pure bit operations, NaNs included.

## Examples
```nasm
    xorps xmm0, xmm0            ; xmm0 = 0.0 in every lane: the standard zeroing idiom
```

Sign manipulation, checked in gdb (`neg5: dq -5.0, 6.0`; masks 16-byte aligned):
```nasm
section .rodata
align 16
signmask: dq 0x8000000000000000, 0x8000000000000000
absmask:  dq 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
neg5:     dq -5.0, 6.0

section .text
    movapd xmm5, [neg5]
    xorpd xmm5, [signmask]      ; negate:  {5, -6}
    movapd xmm6, [neg5]
    andpd xmm6, [absmask]       ; fabs:    {5, 6}
    movapd xmm7, [signmask]
    andnpd xmm7, [neg5]         ; ~sign & x = fabs: {5, 6}
```

`copysign(x, y)` (magnitude of `x`, sign of `y`):
```nasm
    andpd xmm0, [absmask]       ; |x|
    andpd xmm1, [signmask]      ; sign of y
    orpd xmm0, xmm1
```

Selecting with a compare mask (`r = a < b ? a : b` per lane, written out; `minpd` does this one directly):
```nasm
    movapd xmm2, xmm0
    cmpltpd xmm2, xmm1          ; mask = a < b
    andpd xmm0, xmm2            ; a where mask
    andnpd xmm2, xmm1           ; b where not mask
    orpd xmm0, xmm2             ; combine
```

## Notes
- **Zeroing idiom.** `xorps xmm0, xmm0` (or `pxor`, `vxorps`) is recognized by the CPU as dependency-free and costs no execution unit on modern cores. `xorps` is the shortest (3 bytes). [[Doubles and SSE Registers]] uses `xorpd xmm0, xmm0` for `0.0`; same effect.
- Masks for the legacy forms must be in aligned memory or a register: an unaligned 16-byte constant crashes with `SIGSEGV`, which is easy to cause by placing `dq` constants after an odd number of 8-byte values. Put `align 16` before each 16-byte constant.
- `xorps` and [[PXOR]] produce identical bits. Using the float-domain form for float data (and `pxor` for integers) avoids a possible bypass delay on some CPUs.
- The `ps` and `pd` versions are interchangeable in effect; `ps` is one byte shorter.
- For a scalar double only the low lane matters, but these instructions always operate on all 128 bits.

## See also
- [[PXOR]] (integer domain)
- [[Floating-Point Comparisons]] (masks)
- [[Packed Floating-Point Arithmetic#Absolute value, negation and select without branches]]
- [[SUBSD]], [[MINSD]]
