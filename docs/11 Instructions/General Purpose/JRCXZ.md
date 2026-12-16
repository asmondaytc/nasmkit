---
tags: [instruction, group/control-flow]
aliases: [JECXZ]
---
# JRCXZ

Jump if `rcx` is zero. `jecxz` tests `ecx` instead. Neither reads nor writes the flags.

**Forms:** `jrcxz rel8` (`E3 cb`) · `jecxz rel8` (`67 E3 cb`) · **Extension:** base

## Operation
```text
jrcxz:  if rcx == 0: rip = next + sign_extend(rel8)
jecxz:  if ecx == 0: rip = next + sign_extend(rel8)
```
Short form only (−128 … +127 bytes). 16-bit `jcxz` cannot be encoded in 64-bit mode (NASM: `invalid operand sizes for instruction`).

## Flags
Not affected.

## Examples
```nasm
    ; rcx = element count, possibly zero
    jrcxz .empty            ; LOOP would run 2^64 times with rcx = 0
.next:
    ; ... process one element ...
    loop .next
.empty:
```
Checked on this machine: with `rcx` = 0, `jrcxz` is taken.

## Notes
- Its use is the guard in front of a [[LOOP]], or in front of a [[REP]] string instruction when you want to skip setup work.
- When the flags do not matter, `test rcx, rcx` / `jz` does the same thing, has a near form, and fuses into one operation on modern cores.
- `jecxz` ignores the upper half of `rcx`. After a 32-bit write to `ecx` the upper half is zero anyway (see [[Operand Sizes and Zero Extension]]).

## See also
- [[LOOP]], [[Jcc]], [[REP]]
