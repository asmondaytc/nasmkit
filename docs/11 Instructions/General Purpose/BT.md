---
tags: [instruction, group/bit]
---
# BT

Bit test: copy one selected bit of the first operand into CF. The operand is not changed.

**Forms:** `bt r/m16/32/64, r16/32/64` · `bt r/m16/32/64, imm8` · no 8-bit form · **Extension:** base

## Operation
```text
BASE   := first operand ; OFFSET := second operand
if BASE is a register or OFFSET is an immediate: OFFSET := OFFSET mod operand size
CF := bit OFFSET of BASE
(if BASE is memory and OFFSET a register, the bit is at byte BASE + (OFFSET >> 3), signed, bit OFFSET & 7)
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| the selected bit (before any change) | undefined | undefined | not affected | undefined | undefined |

On this machine (Zen 3) OF, SF, AF and PF are left unchanged, but do not rely on that.

## Examples
```nasm
    mov eax, 0b1010
    bt eax, 1                 ; CF = 1 (bit 1 is set)
    bt eax, 0                 ; CF = 0
    jc .set                   ; branch on the bit

    mov eax, 6
    bt eax, 1
    setc dl                   ; dl = 1: the bit as a 0/1 value

    mov ecx, 33
    bt eax, ecx               ; register form: 33 mod 32 = 1, CF = 1 (for eax = 0b1010)

    ; a bitmap in memory: is bit rcx of the bitmap set?
    bt [bitmap], rcx
    jc .member
```
Results checked in gdb.

## Notes
- **Bit offset rules.** With a register destination the offset is taken modulo the size (`bt eax, ecx` with ecx = 33 tests bit 1). With a **memory** destination and an **immediate** offset, the immediate is also taken modulo the size. With a memory destination and a **register** offset, the offset is a signed index into a bit string that can reach far beyond the operand: `bt [buf], rcx` with rcx = 67 tests bit 3 of the byte at `buf+8`, and negative offsets go backwards. Verified: `bt dword [buf], 35` tests bit 3 of `buf`, but `mov ecx, 35` / `bt dword [buf], ecx` tests bit 3 of `buf+4`.
- `bt`-family instructions with a memory operand and a register offset are slow (around 10 micro-ops on many CPUs). For hot code load the word and use the register form, or compute the mask with `shl`/`shlx`.
- **`bt` vs [[TEST]]:** `test eax, 1 << 5` needs a constant mask and sets ZF; `bt eax, ecx` takes the bit number in a register and sets CF. Use `jc`/`jnc`, [[SETcc|setc]] or `cmovc` after `bt`.
- `bt rax, 40` reaches bits above 31, which `test` with an imm32 cannot.
- In C: `if (x & (1UL << n))`. GCC often emits `bt` for this when `n` is a variable.

## See also
- [[BTS]], [[BTR]], [[BTC]], [[TEST]], [[SETcc]], [[Jcc]]
- [[Flags Register]]
