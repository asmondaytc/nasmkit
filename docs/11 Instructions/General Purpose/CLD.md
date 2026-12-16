---
tags: [instruction, group/flags, group/string]
aliases: [STD]
---
# CLD

`cld` clears the direction flag (DF = 0): string instructions then walk **upward** through memory (`rsi`/`rdi` increase). `std` sets it (DF = 1): they walk downward.

**Forms:** `cld` (`FC`) · `std` (`FD`) · **Extension:** base

## Operation
```text
cld:  DF = 0          ; movs/stos/lods/cmps/scas add the element size to rsi/rdi
std:  DF = 1          ; ... subtract it
```

## Flags
Only DF changes. CF, OF, SF, ZF, AF, PF are not affected.

## Examples
Read a string backwards with `lodsb`:
```nasm
    std                     ; walk downward
    lea rsi, [src+4]        ; src = "hello world"
    lodsb                   ; al = 'o' (src[4]), rsi -> src+3
    lodsb                   ; al = 'l' (src[3]), rsi -> src+2
    cld                     ; ALWAYS restore DF = 0
```
Checked on this machine: the second `lodsb` gives `0x6c` (`'l'`) and `rsi` ends at `src+2`.

Overlapping copy where the destination is above the source (`memmove` case): copy from the end down.
```nasm
    ; copy rcx bytes from rsi to rdi, rdi > rsi, regions overlap
    lea rsi, [rsi + rcx - 1]
    lea rdi, [rdi + rcx - 1]
    std
    rep movsb
    cld
```

## Notes
- **The ABI rule:** DF must be 0 on every function call and return (System V AMD64 ABI). The kernel also starts your program with DF = 0. So you never need `cld` at the start of a program, but you must `cld` after any `std` before calling anything or returning.
- Backward `rep movsb` does not get the fast-string optimisation on most CPUs; it can be much slower than a forward copy. See [[REP]].
- Signal handlers are entered with DF = 0 regardless of what your code had.

## See also
- [[MOVS]], [[STOS]], [[LODS]], [[CMPS]], [[SCAS]], [[REP]]
- [[Flags Register]]
- [[CLC]]: the carry flag
