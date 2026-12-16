---
tags: [instruction, group/bit]
---
# TZCNT

Count trailing zeros: the number of 0 bits below the lowest 1 bit, i.e. the index of the lowest set bit. Defined for zero input (gives the operand size).

**Forms:** `tzcnt r16, r/m16` · `tzcnt r32, r/m32` · `tzcnt r64, r/m64` · **Extension:** BMI1 (CPUID.(EAX=7,ECX=0):EBX bit 3). On this machine (Zen 3): yes. Intel since Haswell, AMD since Piledriver.

## Operation
```text
DEST := number of trailing zero bits in SRC   ; = operand size if SRC == 0
CF := (SRC == 0)
ZF := (DEST == 0)                              ; i.e. bit 0 of SRC was 1
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 1 if SRC = 0 | undefined | undefined | 1 if result = 0 | undefined | undefined |

## Examples
```nasm
    mov ecx, 0b101000
    tzcnt eax, ecx            ; eax = 3

    xor ecx, ecx
    tzcnt eax, ecx            ; eax = 32, CF = 1
    tzcnt rdx, rcx            ; rdx = 64, CF = 1

    mov rax, -1
    tzcnt ax, cx              ; 16-bit: ax = 16, rest of rax kept (rax = 0xffffffffffff0010)

    ; visit every set bit of rax
.next:
    tzcnt rcx, rax            ; index of lowest set bit, CF = 1 when rax is 0
    jc .done
    btr rax, rcx              ; clear it (or: blsr rax, rax)
    ; ... use rcx ...
    jmp .next
.done:
```
All checked in gdb (the loop runs 3 times for rax = 0b1011).

## Notes
- **Same result as [[BSF]] for non-zero input**, so on a CPU without BMI1 (where `tzcnt` runs as `rep bsf` = `bsf`) only the zero case and the flags differ. That makes `tzcnt` safer to use unconditionally than [[LZCNT]].
- Unlike `bsf`, the destination is always written (the 32-bit form zero-extends normally).
- In C: `__builtin_ctz()` (undefined for 0), C23 `stdc_trailing_zeros()`.

## See also
- [[BSF]], [[LZCNT]], [[POPCNT]], [[BLSR]], [[BLSI]], [[BTR]]
- [[BMI1 and BMI2]], [[CPU Feature Detection]]
