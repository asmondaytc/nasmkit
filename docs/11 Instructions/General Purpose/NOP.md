---
tags: [instruction, group/system]
---
# NOP

No operation: takes up space and does nothing. The one-byte `nop` (`90`) and the multi-byte `nop r/m` (`0F 1F /0`) are used to pad code, mainly to align loop starts and function entries.

**Forms:** `nop` (`90`) · `nop r/m16` · `nop r/m32` · `nop r/m64` (`0F 1F /0`, the operand is not accessed) · **Extension:** base (multi-byte form: every x86-64 CPU)

## Operation
```text
nothing (rip advances)
```
`nop dword [rax+rax+0x100]` does **not** read memory; the operand only sets the instruction length.

## Flags
Not affected.

## The recommended multi-byte NOPs
These are the sequences from the Intel and AMD manuals. Encodings checked with `nasm` + `objdump` on this machine (`byte` forces an 8-bit displacement):

| Length | Bytes | NASM |
|---|---|---|
| 1 | `90` | `nop` |
| 2 | `66 90` | `xchg ax, ax` (or `db 0x66, 0x90`) |
| 3 | `0F 1F 00` | `nop dword [rax]` |
| 4 | `0F 1F 40 00` | `nop dword [byte rax+0]` |
| 5 | `0F 1F 44 00 00` | `nop dword [byte rax+rax+0]` |
| 6 | `66 0F 1F 44 00 00` | `nop word [byte rax+rax+0]` |
| 7 | `0F 1F 80 00 00 00 00` | `nop dword [dword rax+0]` |
| 8 | `0F 1F 84 00 00 00 00 00` | `nop dword [dword rax+rax+0]` |
| 9 | `66 0F 1F 84 00 00 00 00 00` | `nop word [dword rax+rax+0]` |

Longer padding repeats `66` prefixes (`66 66 2E 0F 1F 84 …`, as GCC emits) or uses several NOPs.

## Examples
You rarely write NOPs by hand. Ask NASM to align with efficient NOPs instead:

```nasm
%use smartalign             ; NASM's standard macro package
alignmode p6                ; use the long 0F 1F NOPs
section .text
    ret
    align 16                ; pads with 0F 1F 84 00 00 00 00 00 / 0F 1F 80 00 00 00 00
loop_start:
```
Checked: after a 1-byte `ret`, `align 16` produced one 8-byte and one 7-byte NOP. See [[Sections and Directives]] and [[Standard Macros and Predefined Symbols]].

## Notes
- **`xchg eax, eax` is not a NOP in 64-bit mode.** It is encoded `87 C0` and clears the upper half of `rax` (any 32-bit write does). NASM encodes `nop` as `90`, which the CPU special-cases as a true no-op even though `90` is historically `xchg eax, eax`.
- `pause` (`F3 90`) is a spin-wait hint, not a plain NOP; see [[PAUSE]].
- Without `smartalign`, NASM's `align` in a code section pads with single-byte `90`s. That is correct, only slightly slower to decode when the padding is executed.
- `endbr64` (`F3 0F 1E FA`) is a NOP on CPUs without CET; it marks valid indirect-branch targets when CET is enabled.
- NOPs are sometimes used as patch space (`nop` sleds for hot-patching) and in exploit code; neither concerns normal programs.

## See also
- [[PAUSE]], [[XCHG]]
- [[Sections and Directives]]: `align`
- [[Instruction Performance Basics]]: alignment
