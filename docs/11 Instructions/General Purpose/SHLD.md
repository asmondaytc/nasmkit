---
tags: [instruction, group/shift]
---
# SHLD

Double-precision shift left: shift the destination left and fill the vacated low bits from the **top** bits of a second register (which is not changed). Used to shift values wider than one register.

**Forms:** `shld r/m16, r16, imm8` · `shld r/m16, r16, cl` · same for 32 and 64 bits · no 8-bit form · **Extension:** base

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (16/32-bit)
if count == 0: nothing changes (flags included; a 32-bit register destination is still zero-extended)
else:
    DEST := (DEST << count) OR (SRC >> (size - count))
    CF   := last bit shifted out of DEST
    OF   := (count == 1) ? (sign changed) : undefined
16-bit with count > 16: result and flags undefined
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| last bit shifted out | count 1 only; otherwise undefined | top bit of result | result = 0 | undefined | parity of low byte |

## Examples
```nasm
    mov eax, 0x12345678
    mov edx, 0xabcdef01
    shld eax, edx, 8          ; eax = 0x345678ab (top byte of edx shifted in), edx unchanged

    ; shift the 128-bit value rdx:rax left by 4
    mov rax, 0x8000000000000001
    mov rdx, 1
    shld rdx, rax, 4          ; high limb first: rdx = 0x18
    shl rax, 4                ; then the low limb: rax = 0x10

    mov eax, 0x1234
    mov edx, 0xabcd
    shld ax, dx, 4            ; ax = 0x234a
```
All checked in gdb.

## Notes
- **Order matters for multi-word shifts:** update the high word with `shld` first (it needs the original low word), then shift the low word.
- The count must be less than the operand size; for a 128-bit shift by 64 or more, move whole registers instead.
- In C: `unsigned __int128` shifts compile to `shld`/`shl` plus a test of bit 6 of the count.

## See also
- [[SHRD]], [[SHL]], [[RCL]]
- [[Flags Register]]
