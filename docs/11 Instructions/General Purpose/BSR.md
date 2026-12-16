---
tags: [instruction, group/bit]
---
# BSR

Bit scan reverse: find the index of the **highest** set bit of the source, which is floor(log2(x)). If the source is 0, ZF is set and the destination is undefined (unchanged on real CPUs).

**Forms:** `bsr r16, r/m16` · `bsr r32, r/m32` · `bsr r64, r/m64` · **Extension:** base. Related: [[LZCNT]] (ABM/LZCNT), which counts leading zeros instead.

## Operation
```text
if SRC == 0:
    ZF := 1 ; DEST := undefined (AMD: unchanged)
else:
    ZF := 0 ; DEST := index of the highest 1 bit of SRC
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| undefined | undefined | undefined | 1 if SRC = 0, else 0 | undefined | undefined |

## Examples
```nasm
    mov ecx, 0b101000
    bsr eax, ecx              ; eax = 5

    mov eax, 99
    xor ecx, ecx
    bsr eax, ecx              ; ZF = 1, eax still 99 (Zen 3)

    ; count leading zeros from BSR (input must be non-zero): clz = 31 - bsr = bsr XOR 31
    mov ecx, 1
    bsr eax, ecx
    xor eax, 31               ; eax = 31
```

## Notes
- **BSR is not LZCNT.** For x = 0x10, `bsr` gives 4 (bit index) and `lzcnt` (32-bit) gives 27 (count of zeros above it): `lzcnt = size - 1 - bsr`. Both checked here.
- **LZCNT on old CPUs:** `lzcnt` is encoded as `rep bsr`. On a CPU without ABM/LZCNT (Intel before Haswell) it silently runs as `bsr` and returns the bit index instead of the count: a wrong answer, not a fault. Check the LZCNT bit with [[CPUID]] (leaf 0x80000001, ECX bit 5) or use `bsr`. See [[CPU Feature Detection]].
- Zero input: same caveats as [[BSF]].
- Uses: floor(log2 x), the number of bits needed to store x (`bsr` + 1), the highest priority bit in a mask, normalising for fixed point.
- In C: `31 - __builtin_clz(x)` / `63 - __builtin_clzll(x)`; C23 `stdc_bit_width(x) - 1`.

## See also
- [[LZCNT]], [[BSF]], [[TZCNT]], [[POPCNT]]
- [[Flags Register]]
