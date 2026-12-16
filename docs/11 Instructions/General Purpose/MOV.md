---
tags: [instruction, group/data-movement]
---
# MOV

Copy a value from the source operand to the destination operand. The source is unchanged. No flags change.

**Forms:** `mov r, r/m` · `mov r/m, r` · `mov r, imm` · `mov r/m, imm` · `mov r64, imm64` · `mov rax/eax/ax/al, [moffs64]` and back · `mov r/m, Sreg` · operand sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := SRC
if DEST is a 32-bit register: bits 63..32 of the full 64-bit register := 0
if DEST is an 8- or 16-bit register: the other bits of the 64-bit register are unchanged
```

| Form | Source | What happens |
|---|---|---|
| `mov r64, r/m64` | register or memory | 64-bit copy |
| `mov r32, r/m32` | register or memory | 32-bit copy, upper half of the destination cleared |
| `mov r16, r/m16` / `mov r8, r/m8` | register or memory | partial write, rest of the register kept |
| `mov r/m64, imm32` | 32-bit immediate | immediate is **sign-extended** to 64 bits |
| `mov r32, imm32` | 32-bit immediate | upper half cleared (so the value is zero-extended) |
| `mov r64, imm64` | full 64-bit immediate | the only instruction with an 8-byte immediate (GAS calls it `movabs`) |
| `mov rax, [qword abs addr]` | 64-bit absolute address | the "moffs" form; only with `al/ax/eax/rax` (GAS: `movabs`) |

Two memory operands are not allowed: `mov [a], [b]` is an error. Copy through a register.

## Flags
Not affected.

## Examples
```nasm
    mov rax, -1
    mov eax, 1             ; rax = 0x0000000000000001  (upper half cleared)

    mov rax, -1
    mov al, 0              ; rax = 0xffffffffffffff00  (only al written)

    mov rax, -1
    mov ax, 0              ; rax = 0xffffffffffff0000  (only ax written)

    mov qword [buf], -2    ; stores 0xfffffffffffffffe (imm32 sign-extended)
    mov rax, 0x123456789abcdef0   ; 10-byte mov r64, imm64
    mov rdx, 0xffffffff    ; NASM encodes this as mov edx, 0xffffffff: rdx = 0x00000000ffffffff
```
All results above were checked in gdb on this machine.

How NASM 3.01 encodes some common forms (from `objdump -d`):

| Source | Bytes | Encoded as |
|---|---|---|
| `mov rax, 0x123456789abcdef0` | `48 b8 f0 de bc 9a 78 56 34 12` | `mov r64, imm64` |
| `mov rax, -1` | `48 c7 c0 ff ff ff ff` | `mov r/m64, imm32` (sign-extended) |
| `mov rax, 5` | `b8 05 00 00 00` | optimised to `mov eax, 5` (same result, 2 bytes shorter) |
| `mov rax, strict qword 5` | `48 b8 05 00 …` | forced 10-byte form |
| `mov rax, [qword abs 0x1000]` | `48 a1 00 10 00 …` | moffs form, absolute 64-bit address |

## Notes
- **32-bit writes zero the upper half; 8- and 16-bit writes do not.** This is the most important rule of x86-64 register writes. `mov eax, ecx` is also the standard way to zero-extend a 32-bit value to 64 bits (there is no `movzx r64, r/m32`). See [[Operand Sizes and Zero Extension]].
- **Immediates are 32 bits, sign-extended.** `mov qword [x], 0x80000000` does not store `0x0000000080000000`: NASM warns `signed dword exceeds bounds` and stores `0xffffffff80000000`. Load a large constant into a register first with `mov r64, imm64`, then store the register.
- **Give a size for memory with an immediate.** Write `mov qword [x], 5`, `mov byte [x], 5`. NASM 3.01 on this machine does *not* reject `mov [rax], 5`: it silently assembles a **byte** store (`c6 00 05`). Older NASM versions reported "operation size not specified". Never rely on the default. See [[Effective Addresses]]. [[Building with nkbuild#The size check|nkbuild]] warns about such lines (`memory operand has no size`), since NASM itself does not.
- Zeroing a register: `xor eax, eax` is shorter than `mov eax, 0` and is recognised by the CPU as dependency-breaking, but it changes the flags. Use `mov eax, 0` when you must keep the flags (for example between a `cmp` and a [[Jcc]]). See [[XOR]].
- `mov` cannot load an address computed from registers into a register without reading memory: use [[LEA]] for that (`lea rsi, [rbx+8]`).
- In nasmkit programs `default rel` is set by `syscalls.inc`, so `mov rax, [label]` is RIP-relative. `mov rax, label` loads the address as a 32-bit sign-extended immediate, which works because nasmkit links non-PIE. See [[Sections and Data]].
- In C terms `mov` is plain assignment: `a = b;`. A load is `x = *p;`, a store `*p = x;`.

## See also
- [[MOVZX]], [[MOVSX]], [[MOVSXD]]: copy and widen
- [[LEA]]: compute an address without reading memory
- [[XCHG]], [[CMOVcc]], [[MOVBE]]
- [[Operand Sizes and Zero Extension]], [[Addressing Modes]], [[Registers and Calling Conventions]]
- [[MOVQ]]: moves between general registers and XMM registers
