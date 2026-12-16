---
tags: [instruction, group/data-movement]
---
# MOVBE

Move data after swapping bytes: a load or store that converts between little-endian and big-endian on the way. One operand must be memory.

**Forms:** `movbe r16/r32/r64, m` · `movbe m, r16/r32/r64` · **Extension:** MOVBE (CPUID.01H:ECX bit 22). Available on this machine (Zen 3); present on Intel since Haswell and on AMD since Excavator/Zen.

## Operation
```text
DEST := ByteSwap(SRC)       ; one operand is memory; no register-to-register form
(32-bit register destination clears bits 63..32; 16-bit destination keeps the rest)
```

## Flags
Not affected.

## Examples
```nasm
    ; buf: dq 0x1122334455667788   (bytes in memory: 88 77 66 55 44 33 22 11)
    movbe rax, [buf]          ; rax = 0x8877665544332211
    movbe edx, [buf]          ; rdx = 0x88776655

    mov eax, 0x11223344
    movbe [buf], eax          ; memory now holds 11 22 33 44: reading dword [buf] gives 0x44332211
```

## Notes
- Useful for parsing network packets and file formats that store big-endian integers (PNG, many protocols).
- Not every x86-64 CPU has it (early Core 2 and older AMD do not). Check with [[CPUID]] if your program must run everywhere, or use `mov` + [[BSWAP]]. See [[CPU Feature Detection]].
- No register-to-register form: `movbe rax, rdx` is an error. Use `mov` + `bswap`.

## See also
- [[BSWAP]], [[MOV]], [[CPU Feature Detection]]
