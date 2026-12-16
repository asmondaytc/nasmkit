---
tags: [instruction, group/data-movement]
---
# MOVSX

Copy an 8- or 16-bit value into a wider register, copying its sign bit into all the new upper bits (sign extension). This is how you load a signed byte or word.

**Forms:** `movsx r16/r32/r64, r/m8` · `movsx r32/r64, r/m16` · **Extension:** base

## Operation
```text
DEST := SignExtend(SRC)          ; SRC is 8 or 16 bits
(a 32-bit DEST also clears bits 63..32: the value is sign-extended to 32 bits only)
```

For a 32-bit source use [[MOVSXD]]. NASM accepts `movsx rax, ecx` and encodes it as `movsxd rax, ecx`.

## Flags
Not affected.

## Examples
```nasm
    mov rax, -1
    mov byte [buf], 0x80
    movsx eax, byte [buf]     ; rax = 0x00000000ffffff80  (-128 as 32 bits, upper half cleared)
    movsx rax, byte [buf]     ; rax = 0xffffffffffffff80  (-128 as 64 bits)
    movsx rdx, word [buf]     ; buf's low word is 0x7780: positive, rdx = 0x7780
```

## Notes
- **Pick the destination size you mean.** `movsx eax, byte [x]` gives a correct `int`, but as a 64-bit value it is a large positive number (`0xffffff80` = 4294967168). If you will use the result as a 64-bit value (an index, a `long`), write `movsx rax, …`.
- In C: `long x = (signed char)c;`. Note that whether plain `char` is signed is platform-specific; on x86-64 Linux it is signed.
- The memory operand needs a size: `byte` or `word`.

## See also
- [[MOVZX]]: the unsigned version
- [[MOVSXD]], [[CDQE]] (sign-extend inside `rax`), [[CQO]]
- [[Operand Sizes and Zero Extension]]
