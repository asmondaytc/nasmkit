---
tags: [instruction, group/bit]
---
# BTC

Bit test and complement: copy the selected bit into CF, then flip it.

**Forms:** `btc r/m16/32/64, r16/32/64` · `btc r/m16/32/64, imm8` · `lock btc m, …` (atomic) · no 8-bit form · **Extension:** base

## Operation
```text
BASE   := first operand ; OFFSET := second operand
if BASE is a register or OFFSET is an immediate: OFFSET := OFFSET mod operand size
CF := bit OFFSET of BASE
bit OFFSET of BASE := NOT bit OFFSET of BASE
(if BASE is memory and OFFSET a register, the bit is at byte BASE + (OFFSET >> 3), signed, bit OFFSET & 7)
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| the selected bit (before any change) | undefined | undefined | not affected | undefined | undefined |

On this machine (Zen 3) OF, SF, AF and PF are left unchanged, but do not rely on that.

## Examples
```nasm
    mov eax, 0xff
    btc eax, 8                ; eax = 0x1ff, CF = 0 (bit 8 was clear, now set)
    btc eax, 8                ; eax = 0xff,  CF = 1
```
Results checked in gdb.

## Notes
- **Bit offset rules.** With a register destination the offset is taken modulo the size (`bt eax, ecx` with ecx = 33 tests bit 1). With a **memory** destination and an **immediate** offset, the immediate is also taken modulo the size. With a memory destination and a **register** offset, the offset is a signed index into a bit string that can reach far beyond the operand: `bt [buf], rcx` with rcx = 67 tests bit 3 of the byte at `buf+8`, and negative offsets go backwards. Verified: `bt dword [buf], 35` tests bit 3 of `buf`, but `mov ecx, 35` / `bt dword [buf], ecx` tests bit 3 of `buf+4`.
- `bt`-family instructions with a memory operand and a register offset are slow (around 10 micro-ops on many CPUs). For hot code load the word and use the register form, or compute the mask with `shl`/`shlx`.
- In C: `old = (x >> n) & 1; x ^= 1UL << n;`

## See also
- [[BT]], [[BTS]], [[BTR]], [[XOR]]
- [[Flags Register]]
