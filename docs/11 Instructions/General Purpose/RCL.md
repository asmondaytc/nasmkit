---
tags: [instruction, group/shift]
---
# RCL

Rotate through carry left: rotate the operand **together with CF** as one (size+1)-bit value. The old CF enters at bit 0; the bit leaving the top goes into CF.

**Forms:** `rcl r/m, 1` · `rcl r/m, imm8` · `rcl r/m, cl` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (other sizes)
8-bit:  count := count mod 9      16-bit: count := count mod 17
repeat count times:
    t    := top bit of DEST
    DEST := (DEST << 1) OR CF
    CF   := t
OF := (count == 1) ? (top bit of result XOR CF) : undefined
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| last bit rotated out | count 1 only; otherwise undefined | not affected | not affected | not affected | not affected |

## Examples
```nasm
    stc
    mov eax, 0x80000000
    rcl eax, 1                ; eax = 1 (old CF came in), CF = 1 (old bit 31), OF=1

    ; shift a 128-bit value rdx:rax left by one bit
    shl rax, 1                ; top bit of rax -> CF
    rcl rdx, 1                ; CF -> bit 0 of rdx

    stc
    mov eax, 1
    rcl al, 9                 ; 9-bit rotation by 9 = no change: al = 1, CF = 1
```
All checked in gdb.

## Notes
- Main use: shifting multi-word values one bit at a time (`shl` + `rcl` chain), and collecting bits from CF (`bt` / `rcl`). For shifts by more than one bit use [[SHLD]].
- `rcl`/`rcr` by more than 1 are slow on most CPUs (several micro-ops). By 1 they are cheap.
- No C equivalent.

## See also
- [[RCR]], [[ROL]], [[SHL]], [[SHLD]], [[ADC]]
- [[Flags Register]]
