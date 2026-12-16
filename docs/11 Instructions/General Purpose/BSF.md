---
tags: [instruction, group/bit]
---
# BSF

Bit scan forward: find the index of the **lowest** set bit of the source. If the source is 0, ZF is set and the destination is (officially) undefined.

**Forms:** `bsf r16, r/m16` · `bsf r32, r/m32` · `bsf r64, r/m64` · **Extension:** base. The modern replacement is [[TZCNT]] (BMI1), which is defined for 0.

## Operation
```text
if SRC == 0:
    ZF := 1
    DEST := undefined (Intel manual); unchanged (AMD manual, and observed on this Zen 3)
else:
    ZF := 0
    DEST := index of the lowest 1 bit of SRC (0 = bit 0)
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| undefined | undefined | undefined | 1 if SRC = 0, else 0 | undefined | undefined |

## Examples
```nasm
    mov ecx, 0b101000
    bsf eax, ecx              ; eax = 3, ZF = 0

    ; zero source: destination left alone on this machine (Zen 3)
    mov rdx, 0x1234
    xor ecx, ecx
    bsf rdx, rcx              ; ZF = 1, rdx still 0x1234

    ; even the 32-bit form does not zero-extend when the source is 0:
    mov rdx, -1
    bsf edx, ecx              ; ZF = 1, rdx still 0xffffffffffffffff

    ; portable "index or 64 if zero" without TZCNT:
    mov eax, 64
    bsf rax, rcx              ; rax = 64 if rcx == 0 on AMD (relies on "unchanged", see notes)
```
All checked in gdb on an AMD Ryzen 5 5600X.

## Notes
- **Always check ZF (or the input) before using the result.** `bsf` / `jz .was_zero`.
- **Zero input:** Intel's manual says the destination is undefined; AMD's manual says it is unchanged. Code that must run on both sets a default and branches on ZF, or uses [[TZCNT]].
- On this Zen 3 the 32-bit form with a zero source did **not** clear the upper half of the destination, unlike almost every other 32-bit write. Do not depend on either behaviour.
- **Prefer [[TZCNT]]** on any CPU with BMI1 (Intel Haswell+, AMD Piledriver/Zen+): it returns the operand size (32/64) for a zero input and sets CF. On a CPU without BMI1, `tzcnt` decodes as `rep bsf` and runs as `bsf`, which gives the same answer for every non-zero input.
- In C: `__builtin_ctz()` (undefined for 0, compiled to `bsf` or `tzcnt`), C23 `stdc_trailing_zeros()`.

## See also
- [[TZCNT]], [[BSR]], [[LZCNT]], [[BLSI]], [[BLSR]], [[BT]]
- [[Flags Register]], [[CPU Feature Detection]]
