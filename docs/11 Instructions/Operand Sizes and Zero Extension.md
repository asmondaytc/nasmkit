---
tags: [instruction, concept]
---
# Operand Sizes and Zero Extension

Most general-purpose instructions work on 8, 16, 32 or 64 bits, chosen by the register names or a size keyword. What happens to the **rest** of a 64-bit register after a smaller write is the rule that trips everyone up:

> **A 32-bit write zeroes bits 32–63. An 8- or 16-bit write leaves the other bits unchanged.**

## The register names
| 64-bit | 32-bit | 16-bit | 8-bit low | 8-bit high |
|---|---|---|---|---|
| `rax` | `eax` | `ax` | `al` | `ah` |
| `rbx` | `ebx` | `bx` | `bl` | `bh` |
| `rcx` | `ecx` | `cx` | `cl` | `ch` |
| `rdx` | `edx` | `dx` | `dl` | `dh` |
| `rsi` | `esi` | `si` | `sil` | – |
| `rdi` | `edi` | `di` | `dil` | – |
| `rbp` | `ebp` | `bp` | `bpl` | – |
| `rsp` | `esp` | `sp` | `spl` | – |
| `r8`…`r15` | `r8d`…`r15d` | `r8w`…`r15w` | `r8b`…`r15b` | – |

`sil`, `dil`, `bpl`, `spl` and `r8b`–`r15b` need a REX prefix; `ah`, `bh`, `ch`, `dh` cannot be used in any instruction that has one. So `mov ah, sil` and `mov ah, [r8]` are errors (NASM: `cannot use high byte register in this instruction`). See [[Registers and Calling Conventions#Writing part of a register]].

Memory operands take their size from the register operand, or from a keyword: `byte` (8), `word` (16), `dword` (32), `qword` (64), plus `tword` (80), `oword` (128), `yword` (256), `zword` (512) for x87/SSE/AVX. **Always write the keyword when no register fixes the size**: NASM 3.01 does not reliably reject a missing size (see [[Addressing Modes#Operand size]]).

## What each write size does
```nasm
; zext.asm - what each write size does to the rest of the register
%include "io.inc"

%macro show 1                   ; print rbx in hex with a label
    print_lit %1
    print_hex rbx, 16
    print_nl
%endmacro

section .text
global _start
_start:
    mov rbx, -1                 ; rbx = 0xffffffffffffffff
    mov bl, 0x11                ; 8-bit write: other 56 bits kept
    show "mov bl, 0x11      "
    mov rbx, -1
    mov bh, 0x22                ; bits 8..15 only
    show "mov bh, 0x22      "
    mov rbx, -1
    mov bx, 0x3333              ; 16-bit write: other 48 bits kept
    show "mov bx, 0x3333    "
    mov rbx, -1
    mov ebx, 0x44444444         ; 32-bit write: upper 32 bits ZEROED
    show "mov ebx, 0x444..  "
    mov rbx, -1
    add ebx, 0                  ; any 32-bit result zero-extends
    show "add ebx, 0        "
    mov ebx, 0x80000000
    movsxd rbx, ebx             ; sign-extend 32 -> 64
    show "movsxd rbx, ebx   "
    mov rbx, -1
    movzx ebx, bl               ; zero-extend 8 -> 32 (-> 64)
    show "movzx ebx, bl     "
    mov rbx, 0x7fffffff
    add rbx, 0x7fffffff         ; imm32 is sign-extended to 64 first
    show "rbx+0x7fffffff    "
    mov rbx, 0x1234567800000000
    mov ebx, ebx                ; idiom: clear the upper half
    show "mov ebx, ebx      "
    sys_exit 0
```
```text
mov bl, 0x11      0xffffffffffffff11
mov bh, 0x22      0xffffffffffff22ff
mov bx, 0x3333    0xffffffffffff3333
mov ebx, 0x444..  0x0000000044444444
add ebx, 0        0x00000000ffffffff
movsxd rbx, ebx   0xffffffff80000000
movzx ebx, bl     0x00000000000000ff
rbx+0x7fffffff    0x00000000fffffffe
mov ebx, ebx      0x0000000000000000
```

Why the asymmetry: writing only part of a register forces the CPU to merge the new bits with the old value, which creates a dependency on the previous contents. AMD's 64-bit design made 32-bit writes zero-extend so that the common case has no such dependency. 8/16-bit writes kept their 32-bit-era behaviour for compatibility.

## Immediates
| Instruction | Immediate | What the CPU uses |
|---|---|---|
| `mov r64, imm` | up to 64 bits | NASM picks the shortest: `mov rax, 1` → `mov eax, 1` (`B8`, 5 bytes, zero-extends); `mov rax, -1` → `48 C7 C0 FF FF FF FF` (imm32 sign-extended); `mov rax, 0x123456789` → `movabs` (`48 B8` + 8 bytes) |
| `add`/`sub`/`and`/`or`/`xor`/`cmp`/`test` `r/m64, imm` | 8 or 32 bits | **sign-extended** to 64 |
| `mov r/m64, imm` (to memory) | 32 bits | sign-extended |
| `push imm` | 8 or 32 bits | sign-extended to 64 ([[PUSH]]) |

The trap: a 32-bit constant with the top bit set becomes **negative**.

| You write | NASM says | You get |
|---|---|---|
| `and rax, 0xffffffff` | warning: `signed dword exceeds bounds` | `and rax, -1`: **nothing** is cleared |
| `add rax, 0x80000000` | same warning | adds `0xffffffff80000000` |
| `mov qword [x], 0xffffffff` | same warning | stores `0xffffffffffffffff` |
| `mov rax, 0x80000000` | no warning | `mov eax, 0x80000000`: correct (zero-extends) |

nkbuild assembles with `-w+error=number-overflow`, so in a nasmkit build these three lines stop with an error instead of a warning ([[NASM Command Line#The command nkbuild runs]]).

Correct versions: `mov eax, eax` to clear the upper half; load large constants into a register with `mov` first.

## Extending explicitly
| To widen | Unsigned (zero-extend) | Signed (sign-extend) |
|---|---|---|
| 8 → 32/64 | `movzx eax, byte [m]` / `movzx eax, al` | `movsx rax, byte [m]` |
| 16 → 32/64 | `movzx eax, word [m]` | `movsx rax, word [m]` |
| 32 → 64 | `mov eax, eax` / `mov eax, [m]` (a plain 32-bit `mov`) | `movsxd rax, dword [m]` / `movsxd rax, eax` |
| within `rax` | | `cbw` (al→ax), `cwde` (ax→eax), `cdqe` (eax→rax) |
| into `rdx:rax` for division | `xor edx, edx` | `cwd`, `cdq`, `cqo` |

There is no `movzx r64, r/m32`: the plain 32-bit `mov` already does it. See [[MOVZX]], [[MOVSX]], [[MOVSXD]], [[CDQE]], [[CQO]].

## Partial-register costs
- Writing `al`/`ax` and then reading `eax`/`rax` needs a merge. Intel cores since Haswell handle this cheaply for the low byte (possibly an extra merge µop for `ah`); older Intel cores stalled for several cycles. AMD cores do not rename partial registers separately, so a partial write simply depends on the old value.
- `xor eax, eax` before a `setcc al` or a byte load, or `movzx` instead of a byte `mov`, avoids both the dependency and the merge. See [[Instruction Performance Basics]].
- `mov al, [m]` keeps a dependency on the old `rax`; `movzx eax, byte [m]` does not.

## Address size
Addresses are 64-bit. Using a 32-bit register in an address (`[eax]`) adds a `67` prefix and computes a 32-bit address, truncating at 4 GiB; stack and `mmap` addresses do not fit. Write `[rax]`.

## Notes
- A function that receives a 32-bit `int` in `edi` cannot assume anything about the upper half of `rdi` (the ABI leaves it unspecified); use `movsxd rdi, edi` or `mov edi, edi` before using it in a 64-bit address.
- 16-bit operations need a `66` prefix and are slightly larger; on some Intel cores a 16-bit immediate with that prefix (length-changing prefix) slows decoding. Prefer 32-bit operations when the upper bits do not matter.
- In `inc`, `add`, … the **flags** reflect the operand size: `add al, 1` with `al` = `0xFF` sets CF and ZF even though `rax` as a whole is not zero. See [[Flags Register]].

## See also
- [[Registers and Calling Conventions]]
- [[MOV]], [[MOVZX]], [[MOVSX]], [[MOVSXD]], [[CDQE]], [[CQO]]
- [[Addressing Modes]]
- [[Numbers Characters and Strings]]: how NASM reads constants
- [[Instruction Performance Basics]]
