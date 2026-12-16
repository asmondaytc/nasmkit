---
tags: [instruction, group/logic]
---
# OR

Bitwise inclusive OR: each result bit is 1 where either operand has a 1. Used to set bits and to combine flag values.

**Forms:** `or r/m, r` · `or r, r/m` · `or r/m, imm8/imm32` (sign-extended) · `or al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST OR SRC
CF := 0 ; OF := 0
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 | 0 | top bit of result | result = 0 | undefined | parity of low byte |

## Examples
```nasm
    mov eax, 0x0f
    or eax, 0xf0              ; eax = 0xff

    mov eax, 'A'
    or al, 0x20               ; al = 'a' (set bit 5: ASCII to lower case)

    mov rax, 5
    or rax, -1                ; rax = -1 (3-4 bytes; shorter than mov rax, -1)

    ; open flags are bit sets combined with OR (at assembly time here)
    mov esi, O_WRONLY | O_CREAT | O_TRUNC
```

## Notes
- Flag constants such as `O_CREAT`, `PROT_READ`, `MAP_PRIVATE` are single bits; combine them with `|` in the expression (NASM evaluates it at assembly time) or with `or` at run time. See [[File and IO Constants]], [[Memory Constants]], [[Expressions and Operators]].
- `or eax, eax` sets ZF/SF like `test eax, eax` but writes the register; prefer [[TEST]].
- `or reg, -1` sets a register to all ones in 3-4 bytes, but it depends on the old value; `mov rax, -1` (7 bytes) does not.
- With [[LOCK]], `lock or [mem], r` is an atomic OR.
- In C: `a |= b;`.

## See also
- [[AND]], [[XOR]], [[NOT]], [[BTS]], [[TEST]]
- [[Flags Register]]
