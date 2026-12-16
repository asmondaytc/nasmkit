---
tags: [instruction, group/sse-move]
aliases: [MOVUPD]
---
# MOVUPS

Move 16 bytes with no alignment requirement: load an `xmm` register from any address, store it to any address, or copy registers. `movupd` is the same for doubles.

**Forms:** `movups xmm, xmm/m128` · `movups m128, xmm` · `movupd` (same forms) · VEX: `vmovups xmm/ymm, xmm/ymm/m` and the store · **Extension:** SSE (`movupd`: SSE2; VEX: AVX)

## Operation
```text
DEST[127:0] := SRC[127:0]           (any address)
(VEX.256: 32 bytes; VEX.128 zeroes bits 255:128)
```

## Flags
Not affected.

## Examples
```nasm
    movups xmm0, [rsi]          ; 16 bytes from wherever rsi points
    movups [rdi], xmm0          ; and store them: a 16-byte memcpy step
    vmovups ymm0, [rsi + 32]    ; AVX: 32 bytes
```

[[MOVAPS]] shows `movups xmm0, [buf + 4]` succeeding where `movaps` faults.

A copy loop for a buffer whose length is a multiple of 16:
```nasm
    xor eax, eax
.copy:
    movups xmm0, [rsi + rax]
    movups [rdi + rax], xmm0
    add rax, 16
    cmp rax, rcx
    jb .copy
```

## Notes
- On CPUs from about 2008 on (Intel Nehalem, AMD Bulldozer/Zen), `movups` on an address that is in fact aligned is exactly as fast as `movaps`. Misaligned accesses cost little unless they cross a 64-byte cache line (a split load) or a 4 KiB page.
- **Page boundaries:** an unaligned 16-byte load can extend into the next page. If the data ends near the end of a mapped page and the next page is unmapped, the load faults even though the bytes you need are mapped. Scanning loops use aligned loads for this reason: see [[PMOVMSKB]].
- `lddqu` (SSE3) is an alternative unaligned load that was faster on a few old Intel CPUs (Pentium 4) for cache-line-split loads. On current CPUs it behaves like `movdqu`.
- For integer data, [[MOVDQU]] is the conventional name; same effect.

## See also
- [[MOVAPS]], [[MOVDQU]], [[MOVDQA]]
- [[SSE and SSE2 Overview#Alignment]]
- [[SSE Data Movement]]
