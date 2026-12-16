---
tags: [instruction, group/sse-integer]
aliases: [PCMPEQW, PCMPEQD, PCMPEQQ, PCMPGTB, PCMPGTW, PCMPGTD, PCMPGTQ]
---
# PCMPEQB

Compare packed integers lane by lane and write a mask: all ones in each lane where the condition holds, zero elsewhere. `pcmpeq…` tests equality, `pcmpgt…` tests **signed** greater-than. Sizes: bytes (`b`), words (`w`), dwords (`d`), qwords (`q`).

**Forms:** `pcmpeqb xmm1, xmm2/m128` and the same for each mnemonic · VEX: `vpcmpeqb xmm1, xmm2, xmm3/m128` · `ymm` with AVX2 · **Extension:** SSE2 (`pcmpeqq`: SSE4.1; `pcmpgtq`: SSE4.2)

## Operation
```text
pcmpeqb: for i in 0..15:  xmm1.byte[i] := (xmm1.byte[i] == src.byte[i]) ? 0xFF : 0x00
pcmpgtb: for i in 0..15:  xmm1.byte[i] := (signed xmm1.byte[i] > signed src.byte[i]) ? 0xFF : 0x00
(w, d, q: the same with 8, 4, 2 lanes)
```

## Flags
Not affected. Turn the mask into bits with [[PMOVMSKB]] (or `movmskps`/`movmskpd` for dword/qword lanes) and test those.

## Examples
Find every `'a'` in 16 bytes (checked in gdb, `str1: db "abcabcabcabcabca"`, 16-aligned):
```nasm
    movdqa xmm10, [str1]
    mov eax, 'a'
    movd xmm11, eax
    pxor xmm12, xmm12
    pshufb xmm11, xmm12         ; broadcast byte 0 to all 16 lanes
    pcmpeqb xmm10, xmm11        ; 0xFF where the byte is 'a'
    pmovmskb ecx, xmm10         ; ecx = 0x9249: bits 0, 3, 6, 9, 12, 15
```

Signed compare (`sb: db 1, -1, 127, -128, 0…`, `tb` all zero):
```nasm
    movdqa xmm13, [sb]
    pcmpgtb xmm13, [tb]         ; {-1, 0, -1, 0, 0...}: 1 > 0 and 127 > 0 only
```

All ones without a constant: `pcmpeqd xmm0, xmm0`.

## Notes
- **No less-than, no unsigned.** Swap the operands for less-than. For unsigned compares, XOR both with `0x80` per byte first (see [[PXOR]]), or use `pminub` + `pcmpeqb`: `a <= b` exactly when `min(a, b) == a`.
- A NUL search: compare with a zero register (`pxor xmm0, xmm0`). This is the core of the SSE2 `strlen` in [[PMOVMSKB]].
- The result mask can be used directly with `pand`/`pandn`/`por` or `pblendvb` to select bytes.
- Legacy memory operands must be 16-byte aligned. In a string search, load the data with `movdqu` (or aligned `movdqa`) and compare register to register.
- The SSE4.2 string instructions (`pcmpistri`…) are an alternative for searching sets of characters: see [[SSE Integer Instructions#Example - string scanning]].

## See also
- [[PMOVMSKB]], [[PSHUFB]], [[PXOR]]
- [[SSE Integer Instructions]]
- [[Floating-Point Comparisons]] (the float versions: `cmppd`, `cmpps`)
