---
tags: [instruction, group/bit]
---
# BTR

Bit test and reset: copy the selected bit into CF, then clear it to 0.

**Forms:** `btr r/m16/32/64, r16/32/64` · `btr r/m16/32/64, imm8` · `lock btr m, …` (atomic) · no 8-bit form · **Extension:** base

## Operation
```text
BASE   := first operand ; OFFSET := second operand
if BASE is a register or OFFSET is an immediate: OFFSET := OFFSET mod operand size
CF := bit OFFSET of BASE
bit OFFSET of BASE := 0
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
    btr eax, 0                ; eax = 0xfe, CF = 1 (bit was set)

    mov qword [buf], 0xff
    lock btr qword [buf], 0   ; atomic: [buf] = 0xfe, CF = 1

    ; iterate over set bits of rax, clearing each (see also BLSR)
.next:
    tzcnt rcx, rax            ; index of lowest set bit (CF=1 if rax was 0)
    jc .done
    btr rax, rcx              ; clear it
    ; ... use rcx ...
    jmp .next
.done:
```
Results checked in gdb.

## Notes
- **Bit offset rules.** With a register destination the offset is taken modulo the size (`bt eax, ecx` with ecx = 33 tests bit 1). With a **memory** destination and an **immediate** offset, the immediate is also taken modulo the size. With a memory destination and a **register** offset, the offset is a signed index into a bit string that can reach far beyond the operand: `bt [buf], rcx` with rcx = 67 tests bit 3 of the byte at `buf+8`, and negative offsets go backwards. Verified: `bt dword [buf], 35` tests bit 3 of `buf`, but `mov ecx, 35` / `bt dword [buf], ecx` tests bit 3 of `buf+4`.
- `bt`-family instructions with a memory operand and a register offset are slow (around 10 micro-ops on many CPUs). For hot code load the word and use the register form, or compute the mask with `shl`/`shlx`.
- In C: `old = (x >> n) & 1; x &= ~(1UL << n);`
- To clear the lowest set bit, `blsr` ([[BMI1 and BMI2]]) does it in one instruction without needing the index.

## See also
- [[BT]], [[BTS]], [[BTC]], [[AND]], [[TZCNT]], [[BLSR]]
- [[Flags Register]]
