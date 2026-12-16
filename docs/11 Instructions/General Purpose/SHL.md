---
tags: [instruction, group/shift]
aliases: [SAL]
---
# SHL

Shift left: move all bits toward the most significant end, filling with zeros. The last bit shifted out goes to CF. Shifting left by `n` multiplies by 2^n. `sal` (shift arithmetic left) is the same instruction under another name.

**Forms:** `shl r/m, 1` · `shl r/m, imm8` · `shl r/m, cl` · operand sizes 8/16/32/64 · **Extension:** base. BMI2 adds `shlx` (count in any register, no flags); see [[BMI1 and BMI2]].

## Operation
```text
count := COUNT AND 0x3f   (64-bit operand)  or  COUNT AND 0x1f   (8/16/32-bit operands)
if count == 0: nothing changes, flags included
else:
    CF   := last bit shifted out = bit (size - count) of the original DEST (0 if count > size)
    DEST := DEST << count        ; zeros enter from the right
    OF   := (count == 1) ? (top bit of result XOR CF) : undefined
```
The count register can only be `cl`.

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| last bit shifted out | count 1: set if the sign changed; otherwise undefined | top bit of result | result = 0 | undefined | parity of low byte |

With a (masked) count of 0, **no flags change**.

## Examples
```nasm
    mov eax, 5
    shl eax, 3                ; eax = 40 (5 * 8)

    mov eax, 0x80000001
    shl eax, 1                ; eax = 2, CF=1 (bit 31 fell out), OF=1 (sign changed)

    mov eax, 1
    mov ecx, 33
    shl eax, cl               ; count masked to 33 & 31 = 1: eax = 2, not 0!

    mov eax, 1
    mov ecx, 65
    shl rax, cl               ; 64-bit: 65 & 63 = 1: rax = 2

    mov eax, 1
    mov ecx, 9
    shl al, cl                ; 8-bit: count is masked to 5 bits (9), not 3: al = 0

    mov eax, 0x80000000
    add eax, eax              ; CF=1 ZF=1 OF=1
    mov ecx, 0
    mov eax, 1                ; mov does not change flags
    shl eax, cl               ; count 0: eax = 1, CF ZF OF still set from the add
```
All results checked in gdb on this machine.

## Notes
- **Count masking.** You cannot shift a 32-bit register by 32 to clear it: the count wraps to 0. NASM even accepts `shl eax, 32` (and `shl eax, 33`) as an immediate and the CPU masks it the same way. C makes shifts by ≥ the width undefined for this reason.
- **Count 0 keeps the flags.** Code that shifts by a variable count and then branches on ZF must handle count 0 separately: ZF is whatever it was before.
- **Multiply by a power of two:** `shl rax, 4` = × 16. For × 3, 5, 9 use [[LEA]]; for other constants [[IMUL]]. The result is correct for signed and unsigned values while nothing overflows.
- `shl reg, 1` and `add reg, reg` compute the same value; `add` sets OF/CF the same way and is as fast.
- Variable shift counts in a register other than `rcx`: move the count to `ecx` first, or use `shlx rax, rdx, rsi` (BMI2), which takes any register and leaves the flags alone.
- **A 32-bit shift by 0 still writes the register.** Only the flags are kept; bits 63..32 are cleared as with any 32-bit write. Verified: `mov rax, -1` / `xor ecx, ecx` / `shl eax, cl` leaves rax = 0x00000000ffffffff.
- In C: `a <<= n;`.

## See also
- [[SHR]], [[SAR]], [[ROL]], [[SHLD]], [[SHLX]], [[LEA]], [[IMUL]]
- [[Flags Register]]
