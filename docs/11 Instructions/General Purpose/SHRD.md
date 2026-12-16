---
tags: [instruction, group/shift]
---
# SHRD

Double-precision shift right: shift the destination right and fill the vacated high bits from the **low** bits of a second register (which is not changed).

**Forms:** `shrd r/m16, r16, imm8` · `shrd r/m16, r16, cl` · same for 32 and 64 bits · no 8-bit form · **Extension:** base

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (16/32-bit)
if count == 0: nothing changes (flags included)
else:
    DEST := (DEST >> count) OR (SRC << (size - count))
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
    shrd eax, edx, 8          ; eax = 0x01123456 (low byte of edx shifted in at the top)

    mov cl, 40
    shrd eax, edx, cl         ; 32-bit: count 40 & 31 = 8, same result as above (from the original eax)

    ; shift the unsigned 128-bit value rdx:rax right by 4
    shrd rax, rdx, 4          ; low limb first (needs the original high limb)
    shr rdx, 4                ; then the high limb (sar for signed)
```
Checked in gdb.

## Notes
- For multi-word right shifts update the **low** word first with `shrd`, then the high word.
- Extracting a field that straddles two registers: `shrd rax, rdx, n` gives the 64 bits starting at bit `n` of `rdx:rax`.

## See also
- [[SHLD]], [[SHR]], [[SAR]], [[RCR]]
- [[Flags Register]]
