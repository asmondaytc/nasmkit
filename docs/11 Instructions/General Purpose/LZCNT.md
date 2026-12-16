---
tags: [instruction, group/bit]
---
# LZCNT

Count leading zeros: the number of 0 bits above the highest 1 bit. Defined for zero input (gives the operand size).

**Forms:** `lzcnt r16, r/m16` · `lzcnt r32, r/m32` · `lzcnt r64, r/m64` · **Extension:** LZCNT / ABM (CPUID.80000001H:ECX bit 5). On this machine (Zen 3): yes. Intel since Haswell, AMD since Barcelona (K10).

## Operation
```text
DEST := number of leading zero bits in SRC   ; = operand size if SRC == 0
CF := (SRC == 0)
ZF := (DEST == 0)                             ; i.e. the top bit of SRC was 1
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 1 if SRC = 0 | undefined | undefined | 1 if result = 0 | undefined | undefined |

## Examples
```nasm
    mov ecx, 0b101000
    lzcnt eax, ecx            ; eax = 26
    lzcnt rdx, rcx            ; rdx = 58 (64-bit count)

    xor ecx, ecx
    lzcnt eax, ecx            ; eax = 32, CF = 1
    lzcnt rdx, rcx            ; rdx = 64, CF = 1

    mov ecx, 0x80000000
    lzcnt eax, ecx            ; eax = 0, ZF = 1, CF = 0

    ; floor(log2(1000)) = 63 - lzcnt
    mov rcx, 1000
    lzcnt rax, rcx
    xor eax, 63               ; rax = 9
```
All checked in gdb.

## Notes
- **Not the same as [[BSR]].** `lzcnt` counts zeros from the top; `bsr` returns the bit index. `lzcnt = size - 1 - bsr` for non-zero inputs.
- **Danger on CPUs without LZCNT:** the encoding is `F3 0F BD`, which older CPUs read as `rep bsr` and execute as [[BSR]] without any error. The program then gets bit indices instead of counts. Check with [[CPUID]] if your program may run on pre-Haswell Intel. See [[CPU Feature Detection]].
- ZF here means "result is zero", which is the opposite sense from `bsr`'s "input is zero". Test CF for a zero input.
- In C: `__builtin_clz()` (undefined for 0), `stdc_leading_zeros()` (C23, defined for 0). With `-mlzcnt` or `-march=haswell` they compile to `lzcnt`.

## See also
- [[BSR]], [[TZCNT]], [[POPCNT]], [[BMI1 and BMI2]]
- [[CPU Feature Detection]], [[Flags Register]]
