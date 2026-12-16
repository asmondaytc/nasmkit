---
tags: [instruction, group/arithmetic]
---
# SUB

Subtract the source from the destination and store the difference in the destination. Sets the flags exactly as [[CMP]] does.

**Forms:** `sub r/m, r` · `sub r, r/m` · `sub r/m, imm8/imm32` (sign-extended) · `sub al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST - SRC        ; modulo 2^size
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| borrow: DEST < SRC as unsigned | signed overflow | top bit | result = 0 | borrow from bit 4 | parity of low byte |

## Examples
```nasm
    mov eax, 10
    sub eax, 3                ; eax = 7, all flags clear

    mov eax, 3
    sub eax, 5                ; eax = 0xfffffffe (-2): CF=1 (3 < 5 unsigned), SF=1, OF=0

    mov eax, 0x80000000
    sub eax, 1                ; eax = 0x7fffffff: OF=1 (INT_MIN - 1 overflows), CF=0

    sub rsp, 24               ; reserve stack space (see Stack Alignment)

    mov rax, 7
    sub rax, rax              ; rax = 0, ZF=1 (xor is the usual zeroing idiom)
```

## Notes
- `sub rsp, N` allocates stack space; keep `rsp` 16-byte aligned before a `call`. See [[Stack Alignment]].
- CF after `sub` is the **borrow**: set when the unsigned destination was smaller than the source. That is why `jb` (CF=1) means "below" after a [[CMP]].
- There is no "reverse subtract". For `rax = 10 - rax` write `neg rax` / `add rax, 10`.
- Multi-word subtraction: `sub` the low limbs, then [[SBB]] the higher ones.
- In C: `a -= b;`.

## See also
- [[CMP]] (subtract without storing), [[SBB]], [[DEC]], [[NEG]], [[ADD]]
- [[Flags Register]], [[Condition Codes]]
