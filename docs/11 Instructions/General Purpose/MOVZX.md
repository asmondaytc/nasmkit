---
tags: [instruction, group/data-movement]
---
# MOVZX

Copy an 8- or 16-bit value into a wider register, filling the new upper bits with zeros (zero extension). This is how you load an unsigned byte or word.

**Forms:** `movzx r16/r32/r64, r/m8` · `movzx r32/r64, r/m16` · **Extension:** base

## Operation
```text
DEST := ZeroExtend(SRC)          ; SRC is 8 or 16 bits
(a 32-bit DEST also clears bits 63..32, as every 32-bit write does)
```

There is no `movzx r64, r/m32`: a plain `mov r32, r/m32` already zero-extends to 64 bits. NASM 3.01 accepts `movzx rax, eax` and quietly assembles it as `mov eax, eax`.

## Flags
Not affected.

## Examples
```nasm
    ; buf: dq 0x1122334455667788   (lowest byte 0x88)
    mov rax, -1
    movzx eax, byte [buf]     ; rax = 0x88   (all 64 bits defined)
    movzx ecx, word [buf]     ; rcx = 0x7788
    movzx edx, al             ; zero-extend a byte register
```

## Notes
- Use `movzx eax, byte [p]` rather than `mov al, [p]` when reading bytes from a string: the 32-bit destination writes the whole register, so later code that uses `eax` or `rax` sees a clean value, and there is no partial-register merge. `nk_parse_udec` in `lib/io.asm` reads digits this way (`movzx ecx, byte [rdx]`); see [[parse_udec]].
- Prefer the 32-bit destination (`movzx eax, …`) over `movzx rax, …`: same result, one byte shorter (no REX.W).
- The memory operand needs a size: `byte` or `word`.
- In C: `unsigned x = (unsigned char)c;` or reading a `uint8_t`/`uint16_t` into a wider variable.

## See also
- [[MOVSX]]: the signed version
- [[MOVSXD]]: sign-extend 32 to 64
- [[MOV]], [[Operand Sizes and Zero Extension]]
- [[Strings - Length vs NUL-terminated]]
