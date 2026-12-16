---
tags: [instruction, group/bit]
---
# POPCNT

Population count: the number of 1 bits in the source.

**Forms:** `popcnt r16, r/m16` · `popcnt r32, r/m32` · `popcnt r64, r/m64` · **Extension:** POPCNT (CPUID.01H:ECX bit 23). On this machine: yes. Intel since Nehalem, AMD since Barcelona.

## Operation
```text
DEST := number of 1 bits in SRC
ZF := (SRC == 0)
CF := OF := SF := AF := PF := 0
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 | 0 | 0 | 1 if SRC = 0 | 0 | 0 |

## Examples
```nasm
    mov rcx, 0xff00ff
    popcnt rax, rcx           ; rax = 16

    stc
    xor ecx, ecx
    popcnt rax, rcx           ; rax = 0, ZF = 1, CF = 0 (cleared)

    mov rcx, -1
    popcnt eax, ecx           ; eax = 32 (only the low 32 bits counted)
    popcnt rdx, rcx           ; rdx = 64

    ; parity of a whole register: popcnt and 1
    mov eax, 7
    popcnt eax, eax
    and eax, 1                ; eax = 1 (odd number of 1 bits)
```
All checked in gdb.

## Notes
- Zero input is fine: result 0, ZF = 1.
- PF in the flags register only covers the low 8 bits of a result; `popcnt` + `and 1` gives the parity of the whole value.
- Uses: counting members of a bitmap set, Hamming distance (`xor` then `popcnt`), chess bitboards.
- On several Intel generations (roughly Sandy Bridge to Skylake) `popcnt` has a false dependency on its destination; compilers emit `xor eax, eax` first. Harmless elsewhere.
- In C: `__builtin_popcount()`, C23 `stdc_count_ones()`; compiled to `popcnt` with `-mpopcnt` or a suitable `-march`.

## See also
- [[LZCNT]], [[TZCNT]], [[BSF]], [[BSR]], [[PDEP]], [[PEXT]]
- [[CPU Feature Detection]]
