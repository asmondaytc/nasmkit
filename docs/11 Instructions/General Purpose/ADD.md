---
tags: [instruction, group/arithmetic]
---
# ADD

Add the source to the destination and store the sum in the destination. Sets all the arithmetic flags, so it serves both signed and unsigned addition.

**Forms:** `add r/m, r` · `add r, r/m` · `add r/m, imm8` (sign-extended) · `add r/m, imm32` (sign-extended to 64 for 64-bit operands) · `add al/ax/eax/rax, imm` (short form) · operand sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST + SRC        ; modulo 2^size
(32-bit register destination clears bits 63..32; 8/16-bit keeps the rest)
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| carry out of the top bit (unsigned overflow) | signed overflow | top bit of result | result = 0 | carry out of bit 3 | parity of low byte of result |

## Examples
```nasm
    mov eax, 0x7fffffff
    add eax, 1                ; eax = 0x80000000: OF=1 SF=1 CF=0 (signed overflow only)

    mov eax, 0xffffffff
    add eax, 1                ; eax = 0: CF=1 ZF=1 OF=0 (unsigned overflow only)

    mov eax, 100
    add al, 100               ; al = 200 (0xc8): SF=1 OF=1 CF=0  (-56 as signed byte)

    mov eax, 5
    add eax, -7               ; eax = 0xfffffffe (-2): SF=1 CF=0

    mov qword [buf], 10
    add qword [buf], 5        ; [buf] = 15 (read-modify-write)
```
All flag results checked in gdb.

## Notes
- **One add, two interpretations.** The bits of the result are the same for signed and unsigned numbers. Afterwards test CF ([[Jcc|jc]]/`jnc`) for unsigned overflow, OF (`jo`/`jno`) for signed overflow.
- **Immediates are sign-extended.** `add rax, 0xffffffff` is out of range (NASM warns `signed dword exceeds bounds` and adds -1). The largest positive 64-bit immediate is 0x7fffffff. Small values (-128..127) get the shorter imm8 encoding automatically: `add rax, 100` is `48 83 c0 64`.
- **Size needed for memory + immediate:** write `add qword [x], 1`. NASM 3.01 does not reject `add [rax], 1`; it silently assembles a **word** add (`66 83 00 01`). Always write the size.
- For multi-word (128-bit and wider) addition, follow `add` with [[ADC]].
- `add` with a `lock` prefix and a memory destination is an atomic add; see [[LOCK]] and [[XADD]].
- [[INC]] is `add 1` without touching CF. [[LEA]] adds without touching any flags and can write a third register.
- In C: `a += b;`. Signed overflow is undefined behaviour in C, but on the CPU it wraps and sets OF.

## See also
- [[ADC]], [[SUB]], [[INC]], [[LEA]], [[XADD]], [[ADCX]]
- [[Flags Register]], [[Condition Codes]], [[Jcc]]
