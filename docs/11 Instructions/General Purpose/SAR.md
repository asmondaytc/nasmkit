---
tags: [instruction, group/shift]
---
# SAR

Arithmetic shift right: shift bits toward the least significant end, filling with copies of the **sign bit**. Divides a signed number by 2^n, rounding toward **minus infinity**.

**Forms:** `sar r/m, 1` · `sar r/m, imm8` · `sar r/m, cl` · sizes 8/16/32/64 · **Extension:** base. BMI2: `sarx` (any count register, no flags).

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (other sizes)
if count == 0: nothing changes, flags included
else:
    CF   := bit (count - 1) of the original DEST (the sign bit if count >= size)
    DEST := DEST >> count, top bits filled with the original sign bit
    OF   := (count == 1) ? 0 : undefined
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| last bit shifted out | count 1: 0; otherwise undefined | top bit of result | result = 0 | undefined | parity of low byte |

Count 0: no flags change.

## Examples
```nasm
    mov rax, -7
    sar rax, 1                ; rax = -4  (rounds toward minus infinity; C's -7/2 is -3)

    mov eax, 0x80000000
    sar eax, 1                ; eax = 0xc0000000, OF=0

    mov rax, -5
    sar rax, 63               ; rax = -1: a register full of the sign bit (like cqo)

    ; signed division by 4 with C rounding (toward zero): rax = rax / 4
    mov rdx, rax
    sar rdx, 63               ; rdx = -1 if negative, else 0
    shr rdx, 62               ; rdx = 3 if negative, else 0  (bias = divisor - 1)
    add rax, rdx
    sar rax, 2                ; -7 -> -1, 7 -> 1
```
All checked in gdb.

## Notes
- **`sar` is not quite `/`.** For negative odd values it rounds down (-7 >> 1 = -4) while C's `/` truncates (-7 / 2 = -3). The bias trick above (add 2^k − 1 when negative, then shift) is what compilers emit for `x / 4` on a signed `x`. [[IDIV]] would also do it, much more slowly.
- `sar reg, 63` (or 31) builds a sign mask: -1 for negative values, 0 otherwise. Combine with `xor`/`sub` for branch-free `abs`, or with `and` to select.
- In C: `a >>= n;` on a signed type. (For negative values the C result is implementation-defined; GCC and Clang emit `sar`. C++20 requires the arithmetic shift.)

## See also
- [[SHR]], [[SHL]], [[IDIV]], [[CQO]], [[SARX]]
- [[Flags Register]]
