---
tags: [instruction, group/shift]
---
# RCR

Rotate through carry right: rotate the operand together with CF as one (size+1)-bit value. The old CF enters at the top bit; the bit leaving bit 0 goes into CF.

**Forms:** `rcr r/m, 1` · `rcr r/m, imm8` · `rcr r/m, cl` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
count := COUNT AND 0x3f (64-bit) or AND 0x1f (other sizes)
8-bit:  count := count mod 9      16-bit: count := count mod 17
OF := (count == 1) ? (top bit of DEST XOR CF), computed before rotating : undefined
repeat count times:
    t    := bit 0 of DEST
    DEST := (DEST >> 1) OR (CF << (size - 1))
    CF   := t
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| last bit rotated out | count 1 only; otherwise undefined | not affected | not affected | not affected | not affected |

## Examples
```nasm
    stc
    mov eax, 1
    rcr eax, 1                ; eax = 0x80000000 (old CF on top), CF = 1 (old bit 0), OF=1

    ; shift a 128-bit unsigned value rdx:rax right by one bit
    shr rdx, 1                ; bit 0 of rdx -> CF
    rcr rax, 1                ; CF -> bit 63 of rax

    clc
    mov rax, 3
    rcr rax, 1                ; rax = 1, CF = 1
```
All checked in gdb.

## Notes
- For a signed 128-bit shift start the chain with `sar rdx, 1`.
- For multi-bit shifts across two registers use [[SHRD]].

## See also
- [[RCL]], [[ROR]], [[SHR]], [[SHRD]]
- [[Flags Register]]
