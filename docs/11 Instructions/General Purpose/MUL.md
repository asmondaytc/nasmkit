---
tags: [instruction, group/arithmetic]
---
# MUL

Unsigned multiply. One operand only: it multiplies `al`/`ax`/`eax`/`rax` by the operand and stores the **double-width** product in `ax`, `dx:ax`, `edx:eax` or `rdx:rax`.

**Forms:** `mul r/m8` · `mul r/m16` · `mul r/m32` · `mul r/m64` · **Extension:** base. (BMI2 adds [[MULX]], a flag-free variant with free choice of destinations; see [[BMI1 and BMI2]].)

## Operation
| Operand size | Multiplies | Result in |
|---|---|---|
| 8 | `al` × r/m8 | `ax` (16 bits) |
| 16 | `ax` × r/m16 | `dx:ax` (high in `dx`) |
| 32 | `eax` × r/m32 | `edx:eax` (both upper halves of `rdx`/`rax` cleared) |
| 64 | `rax` × r/m64 | `rdx:rax` (128 bits) |

```text
64-bit: rdx:rax := rax * SRC     (unsigned, full 128-bit product)
CF := OF := (rdx != 0)           ; high half needed?
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 1 if the high half of the product is non-zero | same as CF | undefined | undefined | undefined | undefined |

## Examples
```nasm
    mov rax, 6
    mov rcx, 7
    mul rcx                   ; rdx:rax = 42: rax = 42, rdx = 0, CF=OF=0

    mov rax, 0x100000000      ; 2^32
    mov rcx, 0x100000000
    mul rcx                   ; 2^64: rax = 0, rdx = 1, CF=OF=1

    mov eax, 0x80000000
    mov ecx, 4
    mul ecx                   ; edx:eax = 0x2_00000000: eax = 0, edx = 2 (upper halves cleared)

    mov al, 200
    mov cl, 3
    mul cl                    ; ax = 600 = 0x258, CF=OF=1; rest of rax kept, rdx NOT written
```

## Notes
- **`mul` always overwrites `rdx`** (except the 8-bit form). This is the classic surprise: a value you kept in `rdx` is gone. The nasmkit print macros clobber `rdx` too; see [[Clobbered Registers]].
- **ZF and SF are undefined**, not "set from the result". Do not `jz` after `mul`; `test rax, rax` first.
- If you only need the low half (the C `a * b` with wrap-around), the two- and three-operand [[IMUL]] forms are better: any register, no `rdx` clobber, and the low bits of a signed and an unsigned product are identical.
- Use `mul` when you need the high half: `(unsigned __int128)a * b`, the high 64 bits for fixed-point maths or division by a constant.
- `mul` by a constant: no immediate form. Use [[IMUL]] `r, r/m, imm`, or [[LEA]]/[[SHL]] for small constants.

## See also
- [[IMUL]], [[DIV]], [[MULX]], [[ADC]] (adding 128-bit products), [[LEA]]
- [[Flags Register]], [[Registers and Calling Conventions]]
