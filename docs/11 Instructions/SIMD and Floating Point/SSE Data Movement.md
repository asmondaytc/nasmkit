---
tags: [instruction, simd, family]
---
# SSE Data Movement

Instructions that load, store and copy `xmm` data, move bits between general-purpose and `xmm` registers, and insert or extract single elements. Choosing the right move matters more than it looks: they differ in alignment rules, in how much of the register they write, and in whether the rest is kept or zeroed.

## Full-register moves (128 bits)

| Instruction | Operands | Does | Alignment | Ext. |
|---|---|---|---|---|
| `movaps` / `movapd` | `xmm, xmm/m128` · `m128, xmm` | copy 16 bytes (float / double domain) | 16, faults otherwise | SSE / SSE2 · [[MOVAPS]] |
| `movups` / `movupd` | same | copy 16 bytes | none | SSE / SSE2 · [[MOVUPS]] |
| `movdqa` | same | copy 16 bytes (integer domain) | 16 | SSE2 · [[MOVDQA]] |
| `movdqu` | same | copy 16 bytes | none | SSE2 · [[MOVDQU]] |
| `lddqu` | `xmm, m128` | unaligned load (old CPUs: faster across cache lines) | none | SSE3 |
| `movntps`, `movntpd`, `movntdq` | `m128, xmm` | store bypassing the cache (non-temporal) | 16 | SSE / SSE2 |
| `movntdqa` | `xmm, m128` | non-temporal load (meant for write-combining memory) | 16 | SSE4.1 |
| `maskmovdqu` | `xmm, xmm` | store the bytes whose mask bit is set, to `[rdi]` | none | SSE2 |

The `ps`, `pd` and `dq` versions move the same bits. Pick the one that matches the data: on some CPUs feeding a float instruction from an integer move costs a cycle of bypass delay. `movaps` is one byte shorter than `movapd`/`movdqa` (no `66` prefix), so compilers use it for plain copies.

## Scalar and partial moves

| Instruction | Operands | Does | Rest of the register | Ext. |
|---|---|---|---|---|
| `movsd` | `xmm, m64` | load a double | bits 127..64 **zeroed** | SSE2 · [[MOVSD]] |
| `movsd` | `xmm, xmm` | copy lane 0 | bits 127..64 **kept** | SSE2 · [[MOVSD]] |
| `movsd` | `m64, xmm` | store a double | | SSE2 |
| `movss` | `xmm, m32` / `xmm, xmm` / `m32, xmm` | the same for a float | zeroed / kept | SSE · [[MOVSS]] |
| `movq` | `xmm, r64/m64` · `r64/m64, xmm` · `xmm, xmm` | copy 64 bits | bits 127..64 zeroed | SSE2 · [[MOVQ]] |
| `movd` | `xmm, r32/m32` · `r32/m32, xmm` | copy 32 bits | bits 127..32 zeroed | SSE2 · [[MOVQ]] |
| `movhps`, `movhpd` | `xmm, m64` · `m64, xmm` | load / store the **high** 64 bits | low half kept | SSE / SSE2 |
| `movlps`, `movlpd` | `xmm, m64` · `m64, xmm` | load / store the **low** 64 bits | high half kept | SSE / SSE2 |
| `movlhps` | `xmm, xmm` | dst high half = src low half | low kept | SSE |
| `movhlps` | `xmm, xmm` | dst low half = src high half | high kept | SSE |
| `movddup` | `xmm, xmm/m64` | double in lane 0 → both lanes | | SSE3 |
| `movsldup` | `xmm, xmm/m128` | floats {a,b,c,d} → {a,a,c,c} | | SSE3 |
| `movshdup` | `xmm, xmm/m128` | floats {a,b,c,d} → {b,b,d,d} | | SSE3 |
| `movq2dq`, `movdq2q` | MMX ↔ `xmm` | MMX register moves; avoid | | SSE2 |

The rule for scalar loads: a load from memory zeroes the rest of the register, a register-to-register move keeps it. [[MOVSD]] shows both with gdb.

## Insert and extract single elements

| Instruction | Operands | Does | Ext. |
|---|---|---|---|
| `pinsrb` / `pinsrd` / `pinsrq` | `xmm, r32/m8` · `r32/m32` · `r64/m64`, `imm8` | write byte / dword / qword number `imm8` | SSE4.1 |
| `pinsrw` | `xmm, r32/m16, imm8` | write word number `imm8` | SSE2 |
| `pextrb` / `pextrd` / `pextrq` | `r32/m8`, `r32/m32`, `r64/m64`, `xmm, imm8` | read element `imm8` (bytes and words are zero-extended) | SSE4.1 |
| `pextrw` | `r32, xmm, imm8` | read word `imm8`, zero-extended | SSE2 (memory form SSE4.1) |
| `insertps` | `xmm, xmm/m32, imm8` | insert one float, optionally zero others | SSE4.1 |
| `extractps` | `r32/m32, xmm, imm8` | read the bits of float `imm8` | SSE4.1 |
| `vinsertf128` / `vextractf128` | `ymm, ymm, xmm/m128, imm8` / `xmm/m128, ymm, imm8` | 128-bit halves of `ymm` | AVX ([[AVX and AVX2]]) |
| `vpbroadcastb/w/d/q`, `vbroadcastss/sd` | `xmm/ymm, xmm/m` | one element into every lane | AVX2 / AVX |

`insertps xmm1, xmm2/m32, imm8`: bits 7–6 choose the source lane (ignored for a memory source, which is one float), bits 5–4 the destination lane, bits 3–0 a mask of lanes to set to zero afterwards.

## Moving between general and xmm registers

- `movq rax, xmm0` / `movq xmm0, rax`: the raw 64 bits. This is how a double's bit pattern gets into an integer register (for testing the sign bit, or saving it in a callee-saved register across a C call) and how a constant built with `mov rax, __?float64?__(2.5)` gets into an `xmm` register.
- `movd eax, xmm0` / `movd xmm0, eax`: 32 bits.
- `pextrq`/`pinsrq` reach the upper lane.
- `movmskpd`, `movmskps`, `pmovmskb`: sign bits → a general register ([[PMOVMSKB]]).
- `cvtsi2sd` / `cvttsd2si` convert the value rather than copy the bits ([[Conversion Instructions]]).

## Examples

Checked with gdb on this machine (`f: dd 1.0, 2.0, 3.0, 4.0`, `g: dd 5.0, 6.0, 7.0, 8.0`, both 16-aligned; `by` holds bytes 0..15):

```nasm
    movaps xmm0, [f]
    movhps xmm0, [g]            ; {1, 2, 5, 6}   high 64 bits loaded
    movaps xmm1, [f]
    movlps xmm1, [g]            ; {5, 6, 3, 4}   low 64 bits loaded
    movaps xmm3, [g]
    movaps xmm4, [f]
    movhlps xmm4, xmm3          ; {7, 8, 3, 4}
    movsldup xmm5, [f]          ; {1, 1, 3, 3}
    movdqa xmm6, [by]
    pextrb eax, xmm6, 13        ; eax = 13
    mov rcx, 0x1122334455667788
    pinsrq xmm6, rcx, 1         ; upper qword = rcx
    pextrw edx, xmm6, 7         ; edx = 0x1122
    insertps xmm12, xmm3, 0b10_01_0101  ; xmm12 = {0, 7, 0, 0} (lane 2 of g into lane 1)
    extractps r8d, xmm3, 3      ; r8d = 0x41000000, the bits of 8.0
```

## Non-temporal stores

`movntdq [dst], xmm0` writes around the cache. It is useful only when writing a large buffer (much larger than the cache) that will not be read again soon: a big `memset` or `memcpy`. Non-temporal stores are weakly ordered: finish a sequence of them with `sfence` ([[MFENCE]]) before another thread may read the data. For ordinary code, normal stores are faster.

## Pitfalls

- `movaps`/`movdqa` on an address that is not a multiple of 16 crashes with `SIGSEGV`. See [[MOVAPS]].
- A `movsd`/`movss` register-to-register copy keeps the destination's upper bits, which creates a dependency on the old value. To copy a whole double register use `movaps xmm1, xmm0` (or `movapd`).
- `movq xmm0, xmm1` copies the low 64 bits and **zeroes** the upper 64: it is not a full copy either.
- `movd`/`movq` with a general register are the only way to move raw bits; `mov` cannot name `xmm` registers.
- The `movsd` mnemonic is also the string instruction "move string doubleword": see [[MOVSD]] and [[MOVS]].

## See also
- [[MOVAPS]], [[MOVUPS]], [[MOVDQA]], [[MOVDQU]], [[MOVSD]], [[MOVSS]], [[MOVQ]]
- [[Shuffles and Unpacks]]: rearranging lanes inside registers
- [[SSE and SSE2 Overview#Alignment]]
- [[Structures and Alignment]], [[Sections and Data]]
