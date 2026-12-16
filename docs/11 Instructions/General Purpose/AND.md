---
tags: [instruction, group/logic]
---
# AND

Bitwise AND: each result bit is 1 only where both operands have a 1. Used to clear bits (masking), to keep only some bits, and to align values down.

**Forms:** `and r/m, r` · `and r, r/m` · `and r/m, imm8/imm32` (sign-extended) · `and al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST AND SRC
CF := 0 ; OF := 0
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 | 0 | top bit of result | result = 0 | undefined | parity of low byte |

## Examples
```nasm
    mov eax, 0xf0f0
    and eax, 0x0ff0           ; eax = 0x00f0, CF=0 OF=0

    mov eax, 29
    and eax, 7                ; eax = 5 = 29 % 8 (remainder by a power of two)

    mov rax, 13
    add rax, 15
    and rax, -16              ; rax = 16: round 13 up to a multiple of 16

    mov eax, 'a'
    and al, 0xdf              ; al = 'A' (clear bit 5: ASCII to upper case)

    mov rax, -1
    and al, 0x0f              ; rax = 0xffffffffffffff0f (8-bit write keeps the rest)
```

## Notes
- **Immediate sign extension bites here.** `and rax, 0xfffffff0` does not mean "clear the low 4 bits and keep the high 32": the immediate is sign-extended, NASM warns `signed dword exceeds bounds`, and the result is the same as `and rax, -16` (verified: rax = -1 gives 0xfffffffffffffff0). Here that is what you want; but `and rax, 0xffffffff` does nothing at all (it is `and rax, -1`). To keep only the low 32 bits write `mov eax, eax`.
- `and eax, 0xff` both masks and zero-extends to 64 bits (32-bit write). `movzx eax, al` does the same.
- **Align down** to a power of two `n`: `and rax, -n`. **Align up**: `add rax, n-1` then `and rax, -n`. `and rsp, -16` aligns the stack; see [[Stack Alignment]].
- **Remainder** by a power of two (unsigned): `x % 8` = `and x, 7`.
- To test bits without changing the operand, use [[TEST]]. To clear bits given by a mask register without a `not` first, use `andn` ([[BMI1 and BMI2]]).
- With [[LOCK]], `lock and [mem], r` is an atomic AND.
- In C: `a &= b;`.

## See also
- [[OR]], [[XOR]], [[NOT]], [[TEST]], [[BTR]], [[ANDN]]
- [[Flags Register]]
