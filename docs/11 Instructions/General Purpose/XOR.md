---
tags: [instruction, group/logic]
---
# XOR

Bitwise exclusive OR: each result bit is 1 where the operands differ. `xor reg, reg` is the standard way to set a register to zero.

**Forms:** `xor r/m, r` · `xor r, r/m` · `xor r/m, imm8/imm32` (sign-extended) · `xor al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST XOR SRC
CF := 0 ; OF := 0
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 | 0 | top bit of result | result = 0 | undefined | parity of low byte |

## Examples
```nasm
    mov rax, -1
    xor eax, eax              ; rax = 0 (all 64 bits), ZF=1, CF=0

    mov eax, 'a'
    xor al, 0x20              ; al = 'A' (toggle case)

    xor rax, rdx              ; with rdx = 0 or -1: conditional NOT (see CQO)

    ; swap without a spare register (slower than using a spare register)
    mov eax, 3
    mov edx, 5
    xor eax, edx
    xor edx, eax
    xor eax, edx              ; eax = 5, edx = 3
```

## Notes
- **Zeroing idiom: `xor eax, eax`.** 2 bytes (vs 5 for `mov eax, 0`), and CPUs recognise it as independent of the old value. The 32-bit form zeroes all of `rax`, so `xor rax, rax` (3 bytes) gains nothing; for `r8`–`r15` write `xor r8d, r8d`.
- **It changes the flags** (ZF=1, CF=OF=0). Between a [[CMP]] and its [[Jcc]] or [[SETcc]] use `mov eax, 0` instead. A common pattern for `setcc` is `xor eax, eax` *before* the `cmp`, then `setl al`.
- `xor` with `-1` is the same as [[NOT]] but sets flags.
- In C: `a ^= b;`.

## See also
- [[AND]], [[OR]], [[NOT]], [[BTC]], [[PXOR]] (the SSE version), [[XORPS]]
- [[Flags Register]], [[MOV]]
