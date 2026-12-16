---
tags: [instruction, group/control-flow]
---
# SETcc

Set a byte to 1 if a condition on the flags holds, else to 0. `cc` is any condition code: `sete`, `setl`, `setb`, `seta`, …

**Forms:** `setcc r/m8` (`0F 9x /0`) · **Extension:** base

## Operation
```text
dest8 = condition(cc, RFLAGS) ? 1 : 0
```
Only an 8-bit destination: `al`, `bl`, `sil`, `r8b`, or `byte [mem]`. The other bits of the full register are **not** changed.

The conditions and their aliases are the same as for [[Jcc]]; see [[Condition Codes]].

## Flags
Not affected.

## Examples
```nasm
    mov eax, -1
    cmp eax, 1
    setl bl                 ; bl = 1: -1 < 1 signed
    setb r12b               ; r12b = 0: 0xFFFFFFFF is not below 1 unsigned
```
Checked on this machine (after `movzx`): `setl` gives 1, `setb` gives 0.

A C-style boolean result, `rax = (rdi == rsi)`:
```nasm
    xor eax, eax            ; clear FIRST: xor changes the flags
    cmp rdi, rsi
    sete al                 ; rax = 0 or 1
```
or, when the register cannot be cleared before the compare:
```nasm
    cmp rdi, rsi
    sete al
    movzx eax, al           ; zero-extends into all of rax
```

## Notes
- **Partial register.** `sete al` writes only `al`. If you then read `eax`/`rax`, the old upper bits are still there. Either zero the register before the compare (the `xor` idiom, which also avoids a partial-register merge on some Intel cores) or `movzx` afterwards. See [[Operand Sizes and Zero Extension]].
- To get a mask (0 or −1) instead of 0/1: `sete al` / `movzx eax, al` / `neg eax`, or `sbb eax, eax` straight after a compare when the condition is "below" (CF). See [[SBB]].
- To choose between two values without a branch, use [[CMOVcc]].
- AVX-512 has mask-register compares; SSE has packed compares that produce 0/−1 masks (see [[PCMPEQB]]). `setcc` is for the general-purpose flags only.

## See also
- [[Condition Codes]], [[Flags Register]]
- [[Jcc]], [[CMOVcc]]
- [[CMP]], [[TEST]]
- [[MOVZX]]
