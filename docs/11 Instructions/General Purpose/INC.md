---
tags: [instruction, group/arithmetic]
---
# INC

Add 1 to the operand. Unlike `add x, 1`, it **does not change the carry flag**.

**Forms:** `inc r/m8` · `inc r/m16` · `inc r/m32` · `inc r/m64` · **Extension:** base. (The one-byte `40+r` encodings of 32-bit mode are REX prefixes in 64-bit mode; NASM always uses the `fe/ff /0` form.)

## Operation
```text
DEST := DEST + 1
CF unchanged
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| **not affected** | set if the result overflowed signed (0x7fff… → 0x8000…) | top bit | result = 0 | carry out of bit 3 | parity of low byte |

## Examples
```nasm
    stc                       ; CF = 1
    mov eax, 0xffffffff
    inc eax                   ; eax = 0, ZF=1, CF still 1 (from stc, not from inc)

    clc
    mov eax, 0x7fffffff
    inc eax                   ; eax = 0x80000000, OF=1, SF=1, CF=0

    mov qword [buf], 41
    inc qword [buf]           ; [buf] = 42
```

## Notes
- **CF is not touched.** You cannot detect unsigned wrap-around with `jc` after `inc`; test ZF (`jz`) instead, which is set exactly when the value wrapped to 0. The upside: `inc`/`dec` can count a loop inside an [[ADC]]/[[SBB]] chain without breaking the carry.
- Memory operands need a size: `inc qword [counter]`. NASM 3.01 silently assembles `inc [rbx]` as a **byte** increment.
- `inc`/`dec` are a partial flags update: on some older Intel CPUs a following instruction that reads CF could stall. On current CPUs `inc` is as fast as `add`; compilers use either.
- With [[LOCK]], `lock inc qword [x]` is an atomic increment.
- In C: `++i` or `i++` (as a statement).

## See also
- [[DEC]], [[ADD]], [[ADC]], [[LEA]], [[Flags Register]]
