---
tags: [instruction, group/shift]
---
# ROL

Rotate left: shift bits toward the most significant end; the bits that fall off the top re-enter at the bottom. Nothing is lost. CF receives a copy of the bit that moved into bit 0.

**Forms:** `rol r/m, 1` · `rol r/m, imm8` · `rol r/m, cl` · sizes 8/16/32/64 · **Extension:** base. BMI2 has only a right rotate without flags, `rorx`; a left rotate by `n` is `rorx` by `size - n`.

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (other sizes)
if count == 0: nothing changes, flags included
else:
    DEST := (DEST << (count mod size)) OR (DEST >> (size - count mod size))
    CF   := bit 0 of the result
    OF   := (count == 1) ? (top bit of result XOR CF) : undefined
```
For 8- and 16-bit operands the count is masked to 5 bits first, then taken modulo 8 or 16; CF is still updated when the masked count is a multiple of the size.

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| bit 0 of result | count 1 only; otherwise undefined | not affected | not affected | not affected | not affected |

## Examples
```nasm
    mov eax, 0x80000001
    rol eax, 1                ; eax = 0x00000003, CF=1, OF=1

    mov eax, 0x12345678
    rol eax, 8                ; eax = 0x34567812

    mov eax, 0x1234
    rol ax, 8                 ; ax = 0x3412: swap the two bytes of a 16-bit value

    mov eax, 0x81
    rol al, 9                 ; 9 mod 8 = 1: al = 0x03, CF=1
    rol al, 8                 ; (on 0x81) value unchanged, CF = bit 0 = 1
```
All checked in gdb.

## Notes
- **Rotates only change CF and OF.** ZF/SF/PF keep their old values; do not test ZF after a rotate.
- `rol r16, 8` is the byte swap for 16-bit values ([[BSWAP]] has no 16-bit form).
- Hash functions and checksums use rotates heavily.
- In C there is no rotate operator; `(x << n) | (x >> (32 - n))` with `n` in 1..31 is recognised by GCC/Clang and compiled to `rol`.

## See also
- [[ROR]], [[RCL]], [[SHL]], [[RORX]], [[BSWAP]]
- [[Flags Register]]
