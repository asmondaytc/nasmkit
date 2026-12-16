---
tags: [instruction, group/shift]
---
# ROR

Rotate right: shift bits toward the least significant end; the bits that fall off the bottom re-enter at the top. CF receives a copy of the bit that moved into the top position.

**Forms:** `ror r/m, 1` · `ror r/m, imm8` · `ror r/m, cl` · sizes 8/16/32/64 · **Extension:** base. BMI2: `rorx r, r/m, imm8` (no flags, separate destination).

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (other sizes)
if count == 0: nothing changes, flags included
else:
    DEST := (DEST >> (count mod size)) OR (DEST << (size - count mod size))
    CF   := top bit of the result
    OF   := (count == 1) ? (top bit XOR next-to-top bit of the result) : undefined
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| top bit of result | count 1 only; otherwise undefined | not affected | not affected | not affected | not affected |

## Examples
```nasm
    mov eax, 0x80000001
    ror eax, 1                ; eax = 0xc0000000, CF=1, OF=0

    mov eax, 1
    mov ecx, 36
    ror eax, cl               ; count 36 & 31 = 4: eax = 0x10000000, CF=0

    mov ecx, 0x12345678
    rorx eax, ecx, 8          ; BMI2: eax = 0x78123456, flags untouched
```

## Notes
- Like [[ROL]], `ror` leaves SF, ZF, AF and PF alone.
- In C: `(x >> n) | (x << (32 - n))`, compiled to `ror`.

## See also
- [[ROL]], [[RCR]], [[SHR]], [[RORX]]
- [[Flags Register]]
