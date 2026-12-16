---
tags: [instruction, group/shift]
---
# SHR

Logical shift right: move all bits toward the least significant end, filling with **zeros**. The last bit shifted out goes to CF. Shifting right by `n` divides an **unsigned** number by 2^n (rounding down).

**Forms:** `shr r/m, 1` · `shr r/m, imm8` · `shr r/m, cl` · sizes 8/16/32/64 · **Extension:** base. BMI2: `shrx` (any count register, no flags).

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (other sizes)
if count == 0: nothing changes, flags included
else:
    CF   := bit (count - 1) of the original DEST (0 if count > size)
    DEST := DEST >> count            ; zeros enter from the left
    OF   := (count == 1) ? top bit of the ORIGINAL DEST : undefined
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| last bit shifted out | count 1: original top bit; otherwise undefined | 0 (the new top bit is always 0) | result = 0 | undefined | parity of low byte |

Count 0: no flags change.

## Examples
```nasm
    mov eax, 29
    mov edx, eax
    shr eax, 3                ; eax = 3  (29 / 8)
    and edx, 7                ; edx = 5  (29 % 8)

    mov eax, -16              ; 0xfffffff0
    shr eax, 2                ; eax = 0x3ffffffc: zeros came in, NOT a signed divide

    mov eax, 0x80000000
    shr eax, 1                ; eax = 0x40000000, OF=1 (original top bit was 1)

    mov rax, -1
    mov cl, 60
    shr rax, cl               ; rax = 0xf, CF=1
```

## Notes
- **Unsigned only.** For signed values use [[SAR]]: `shr` on -7 gives a huge positive number (verified: `mov eax, -7` / `shr eax, 1` gives 0x7ffffffc).
- Extract a bit field: `shr rax, 8` / `and eax, 0xff` gets bits 8..15. `bextr` ([[BMI1 and BMI2]]) does both in one instruction.
- `nk_fput_hex` (behind [[print_hex]]) peels off hex digits with `shr rax, 4`.
- The count is masked to 5 or 6 bits as for [[SHL]].
- In C: `a >>= n;` on an **unsigned** type.

## See also
- [[SAR]], [[SHL]], [[SHRD]], [[SHRX]], [[DIV]], [[BEXTR]]
- [[Flags Register]]
