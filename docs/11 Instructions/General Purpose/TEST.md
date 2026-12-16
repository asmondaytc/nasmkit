---
tags: [instruction, group/logic, group/conditional]
---
# TEST

Bitwise AND of two operands that sets the flags and throws the result away. Used to check whether a value is zero or negative, or whether particular bits are set.

**Forms:** `test r/m, r` · `test r/m, imm8/16/32` (imm32 sign-extended for 64-bit) · `test al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
TEMP := FIRST AND SECOND      ; operands unchanged
CF := 0 ; OF := 0 ; SF, ZF, PF from TEMP
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 | 0 | top bit of the AND | AND = 0 | undefined | parity of low byte of the AND |

## Examples
```nasm
    mov eax, 0
    test eax, eax             ; ZF=1: jz / je taken

    mov eax, -3
    test eax, eax             ; SF=1, ZF=0: js taken (negative)

    mov eax, 5                ; binary 101
    test al, 4                ; bit 2 set: ZF=0, jnz taken
    test al, 2                ; bit 1 clear: ZF=1

    test byte [flags], 0x80   ; test a bit in memory
    jnz .is_set

    ; a C-style "if (ptr == NULL)"
    test rdi, rdi
    jz .null
```

## Notes
- **`test reg, reg` is the idiom for "compare with 0"**: shorter than `cmp reg, 0`, and it macro-fuses with the following [[Jcc]]. After it: `jz`/`jnz` for zero, `js`/`jns` for sign, `jle`/`jg` work as signed tests against 0 (because OF=0).
- **Do not use `test` to compare two values.** `test eax, ebx` computes `eax AND ebx`, not equality; use [[CMP]].
- To test one bit by number held in a register, use [[BT]]; `test` needs the mask as a constant.
- Use the smallest operand that holds the mask: `test al, 4` (2 bytes) rather than `test eax, 4` (5 bytes). Mask bits above bit 31 do not fit an imm32: `test rax, 0x80000000` is sign-extended (NASM warns) and tests bits 31–63; use `bt rax, 31` instead.
- There is no `test r, m` / `test r/m, r` difference: the operation is symmetric.
- In C: `if (x == 0)`, `if (x < 0)`, `if (flags & MASK)`.

## See also
- [[CMP]], [[AND]], [[BT]], [[Jcc]], [[SETcc]], [[CMOVcc]]
- [[Flags Register]], [[Condition Codes]]
