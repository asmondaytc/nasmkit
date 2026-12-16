---
tags: [instruction, group/sse-move]
---
# MOVDQA

Move an aligned "double quadword" (128 bits) of integer data: load, store or register copy. Like [[MOVAPS]], the memory address must be a multiple of 16 or the program gets `SIGSEGV`.

**Forms:** `movdqa xmm, xmm/m128` · `movdqa m128, xmm` · VEX: `vmovdqa xmm/ymm, xmm/ymm/m` and the store · AVX-512: `vmovdqa32`, `vmovdqa64` · **Extension:** SSE2 (VEX: AVX)

## Operation
```text
if memory operand and (address mod 16) != 0:  #GP -> SIGSEGV
DEST[127:0] := SRC[127:0]
(VEX.256: 32 bytes, 32-byte alignment)
```

## Flags
Not affected.

## Examples
```nasm
section .rodata
align 16
mask:   times 16 db 0x0F

section .text
    movdqa xmm1, [mask]         ; aligned constant
    movdqa xmm2, xmm0           ; register copy
```

Checked on this machine: with `pad: dq 0, 0` at a 16-aligned address, `movdqa xmm5, [pad + 8]` stops with `Program received signal SIGSEGV`.

## Notes
- The integer-domain twin of `movaps`. Some CPUs (older Intel) add a cycle of bypass latency when integer instructions consume a value moved with a float-domain move, or the reverse, so use `movdqa`/`movdqu` with `p…` instructions and `movaps`/`movups` with `…ps` instructions when it is convenient.
- `movdqa` is one byte longer than `movaps` (the `66` prefix).
- An aligned loop over a buffer: align the start pointer down to 16 (`and rax, -16`) and handle the first partial block with a mask. [[PMOVMSKB]] does this.
- Use [[MOVDQU]] when alignment is unknown.

## See also
- [[MOVDQU]], [[MOVAPS]], [[MOVUPS]]
- [[SSE Integer Instructions]]
- [[SSE and SSE2 Overview#Alignment]]
