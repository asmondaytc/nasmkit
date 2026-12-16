---
tags: [instruction, group/arithmetic]
---
# SBB

Subtract with borrow: subtract the source **and the carry flag** from the destination. Used for multi-word subtraction and for turning CF into an all-ones/all-zeros mask.

**Forms:** same as [[SUB]] · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST - (SRC + CF)
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| borrow out | signed overflow | top bit | result = 0 | borrow from bit 4 | parity of low byte |

## Examples
```nasm
    ; 128-bit subtract: rdx:rax -= 1, with rdx:rax = 1:0
    mov rax, 0
    mov rdx, 1
    sub rax, 1                ; rax = 0xffffffffffffffff, CF = 1 (borrow)
    sbb rdx, 0                ; rdx = 1 - 0 - 1 = 0   -> rdx:rax = 2^64 - 1

    ; mask from a comparison: edx = (eax < 5 unsigned) ? -1 : 0
    mov eax, 3
    cmp eax, 5                ; CF = 1 because 3 < 5
    sbb edx, edx              ; edx = 0 - 1 = 0xffffffff

    mov eax, 5
    cmp eax, 3                ; CF = 0
    sbb eax, eax              ; eax = 0
```

## Notes
- **`sbb reg, reg` idiom:** gives `-CF` (all ones if CF was set, zero otherwise), branch-free. Combine with `and` to select a value: `sbb rcx, rcx` / `and rcx, rdx` gives `CF ? rdx : 0`. After [[NEG]], CF = (value was non-zero), so `neg rax` / `sbb edx, edx` makes edx = -1 for any non-zero rax.
- In C: `unsigned __int128` subtraction compiles to `sub` + `sbb`; `_subborrow_u64()` is the intrinsic.

## See also
- [[SUB]], [[ADC]], [[NEG]], [[SETcc]], [[CMOVcc]]
- [[Flags Register]]
