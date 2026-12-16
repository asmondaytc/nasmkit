---
tags: [instruction, group/data-movement]
---
# MOVSXD

Sign-extend a 32-bit value into a 64-bit register: turn an `int` into a `long`.

**Forms:** `movsxd r64, r/m32` · **Extension:** base (64-bit mode only)

## Operation
```text
DEST[63:0] := SignExtend(SRC[31:0])
```

## Flags
Not affected.

## Examples
```nasm
    mov ecx, -5               ; rcx = 0x00000000fffffffb (a 32-bit write zero-extends)
    movsxd rax, ecx           ; rax = 0xfffffffffffffffb = -5 as 64 bits
    mov edx, ecx              ; rdx = 0x00000000fffffffb = 4294967291 (zero-extended)
```

## Notes
- Needed whenever a signed 32-bit value (a C `int`, the result of a 32-bit computation) is used in a 64-bit address or 64-bit arithmetic: `movsxd rax, dword [idx]` then `mov rbx, [table + rax*8]`. Using the 32-bit register directly would treat -1 as 4294967295.
- For a value already in `eax`, [[CDQE]] does the same thing in 2 bytes.
- For unsigned 32-bit values do not use `movsxd`: a plain `mov r32, r/m32` zero-extends.
- NASM also accepts the spelling `movsx rax, ecx` and emits the same `48 63 c1` encoding.

## See also
- [[MOVSX]], [[MOVZX]], [[CDQE]]
- [[Operand Sizes and Zero Extension]]
