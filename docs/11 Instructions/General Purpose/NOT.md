---
tags: [instruction, group/logic]
---
# NOT

Bitwise complement: flip every bit of the operand (one's complement). Changes no flags.

**Forms:** `not r/m8` · `not r/m16` · `not r/m32` · `not r/m64` · **Extension:** base

## Operation
```text
DEST := NOT DEST
```

## Flags
Not affected. (Unlike `xor reg, -1`, which computes the same value and sets flags.)

## Examples
```nasm
    stc
    mov eax, 0
    not eax                   ; eax = 0xffffffff; CF is still 1

    mov rdx, -1
    not dl                    ; rdx = 0xffffffffffffff00 (8-bit write keeps the rest)

    ; clear the bits of rdx that are set in rcx (rdx &= ~rcx)
    not rcx
    and rdx, rcx              ; or in one instruction: andn rdx, rcx, rdx (BMI1)
```

## Notes
- `not x` = `-x - 1`, so `neg x` = `not x` + 1. See [[NEG]].
- Memory operands need a size: `not qword [mask]`.
- In C: `x = ~x;` (bitwise). Logical `!x` is different: it is `test` + `sete`; see [[SETcc]].

## See also
- [[NEG]], [[XOR]], [[AND]], [[ANDN]]
