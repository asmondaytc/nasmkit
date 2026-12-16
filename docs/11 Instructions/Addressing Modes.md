---
tags: [instruction, concept]
---
# Addressing Modes

How an instruction names its operands: a register, an immediate constant, or a memory location given by an **effective address**. In x86-64 every memory operand has the same general form, and most instructions accept it in one of their operands. NASM's syntax for writing them is in [[Effective Addresses]]; this note is about what the CPU can encode.

## Operand kinds
| Kind | Example | Notes |
|---|---|---|
| register | `rax`, `ecx`, `r9b`, `xmm3` | size given by the register name |
| immediate | `5`, `-1`, `'A'`, `msg_len` | at most 32 bits, sign-extended to 64 (except `mov r64, imm64`) |
| memory | `[rbx + rcx*8 + 16]` | size from the other operand, or an explicit `byte`/`word`/`dword`/`qword` |
| implicit | `rax`/`rdx` in `mul`, `rsi`/`rdi` in `movsb` | not written; part of the instruction |

**At most one memory operand per instruction** (the string instructions and `push m`/`pop m` are the exceptions with implicit second ones). `mov [a], [b]` does not exist: load into a register first.

## The general memory operand
```text
[ base + index*scale + displacement ]
```
| Part | Can be | Optional |
|---|---|---|
| base | any 64-bit general register (`rax` … `r15`, including `rsp` and `rbp`) | yes |
| index | any 64-bit general register **except `rsp`** | yes |
| scale | 1, 2, 4 or 8 (only with an index) | yes |
| displacement | a signed 32-bit constant (8-bit when it fits, chosen by NASM) | yes |

Plus one special mode: **RIP-relative**, `[rel label]` = address of the next instruction + signed 32-bit displacement. It has no base or index.

| Written | Typical use | Encoding example |
|---|---|---|
| `[rbx]` | pointer dereference | `mov rax, [rbx]` |
| `[rbx + 16]` | struct field | `mov rbx, [rdi + 8]` = `48 8B 5F 08` |
| `[rsi + rcx*4]` | array element (`int`) | `mov eax, [rsi + rcx*4]` = `8B 04 8E` |
| `[rbx + rcx*8 + 24]` | field of an array element | |
| `[rcx*8 + table]` | static array (absolute disp32) | `mov rax, [table + rax*8]` = `48 8B 04 C5` + disp32 |
| `[rel label]` | global variable | `mov ebx, [rel numbers+16]` = `8B 1D` + rel32 |

## RIP-relative addressing
In 64-bit mode a plain `[label]` can be encoded two ways: as a 32-bit absolute address, or relative to `rip`. RIP-relative is shorter by a byte, works in position-independent code, and is what you want. nasmkit's `syscalls.inc` sets `default rel`, so `[label]` means `[rel label]` in every nasmkit program. See [[Sections and Directives]].

- RIP-relative **cannot have an index register.** `[table + rax*8]` is always encoded with an absolute 32-bit displacement (relocation `R_X86_64_32S`), even under `default rel`; NASM warns only if you write `rel` explicitly (`indirect address displacements cannot be RIP-relative`). That works in nasmkit programs because they are linked non-PIE at a low address ([[Building with nkbuild#Linking rules]]). For PIE or shared libraries: `lea rdx, [rel table]` then `[rdx + rax*8]`.
- `[abs label]` forces the absolute form.
- `lea rsi, [label]` (RIP-relative) is the position-independent way to get an address into a register; `mov esi, label` (absolute imm32) also works in non-PIE code and is one byte shorter. See [[LEA]].

## Things that cannot be encoded
| You write | Result |
|---|---|
| `[rsp*2]`, `[rax + rsp*4]` | NASM: `invalid 64-bit effective address` (`rsp` cannot be an index) |
| `[rax + rsp]` | accepted: NASM swaps it to `[rsp + rax*1]` (scale 1 is commutative) |
| `[rax*3]`, `[rax*5]`, `[rax*9]` | accepted: NASM rewrites `rax*3` as `[rax + rax*2]` (also `*5`, `*9`) |
| `[rax*6]` | NASM: `invalid 64-bit effective address` (no such scale) |
| `[rax + rbx + rcx]` | NASM: `invalid effective address: too many registers` |
| `[rip + 8]` | NASM: ``symbol `rip' not defined``; write `[rel $ + 8]` or use a label |
| `mov [a], [b]` | NASM: `invalid combination of opcode and operands` (two memory operands) |
| `[eax]` | legal but means a 32-bit address computation (`67` prefix); almost never what you want |
| a 64-bit displacement `[0x123456789]` | warning `dword displacement exceeds bounds`, truncated; see below |

## 64-bit absolute addresses: `movabs`
Exactly one instruction family can use a full 64-bit address: `mov` between `al`/`ax`/`eax`/`rax` and a 64-bit absolute memory address (opcodes `A0`–`A3`, the "moffs" forms). NASM writes it with `abs qword`:

```nasm
    mov rax, [abs qword 0x123456789]    ; 48 A1 89 67 45 23 01 00 00 00
    mov al,  [abs qword 0x1122334455667788]
```
Any other register (`mov ebx, [abs qword …]`) cannot use this form; NASM warns and truncates the address to 32 bits. objdump shows these as `movabs`. You will rarely need them: put the address in a register (`mov rbx, 0x123456789` = `movabs rbx, imm64`) and use `[rbx]`.

## Operand size
When no register fixes the size, state it:
```nasm
    mov dword [counter], 0      ; 4 bytes
    inc qword [rbx]             ; 8 bytes
    movzx eax, byte [rsi]       ; source size
```
**Always write the size.** Older NASM versions stopped with `operation size not specified`; NASM 3.01 on this machine does **not**. Checked: `inc [rbx]` assembled as `inc byte [rbx]`, `mov [rbx], 5` as a byte store, and `add [rbx], 1` as `add word [rbx], 1`, with no warning from NASM even under `-w+all`. `nkbuild` runs its own check and warns about such lines (see [[Building with nkbuild#The size check]]), but only for code it builds; the fix is always to write the size. See [[Operand Sizes and Zero Extension]]. [[Building with nkbuild#The size check|nkbuild]] warns about such lines (`memory operand has no size`), since NASM itself does not.

## Example
```nasm
; addr.asm - the addressing modes at work
%include "io.inc"

section .data
numbers:  dd 10, 20, 30, 40, 50            ; 5 dwords
count     equ ($ - numbers) / 4
point:    dq 3, 4                          ; struct { long x, y; }
grid:     db 1, 2, 3                       ; 2 rows x 3 columns of bytes
          db 4, 5, 6

section .text
global _start
_start:
    ; base + index*scale: walk an array of dwords
    lea rsi, [numbers]          ; RIP-relative address of the array
    xor ecx, ecx
    xor ebx, ebx                ; sum
.sum:
    mov eax, [rsi + rcx*4]      ; numbers[rcx]
    add rbx, rax
    inc ecx
    cmp ecx, count
    jb  .sum
    print_lit "sum:        "
    print_udec rbx
    print_nl

    ; base + displacement: struct fields
    lea rdi, [point]
    mov rbx, [rdi + 8]          ; point.y
    imul rbx, [rdi]             ; * point.x
    print_lit "x*y:        "
    print_udec rbx
    print_nl

    ; base + index*scale + displacement: grid[row][col] = grid + row*3 + col
    mov eax, 1                  ; row
    mov ecx, 2                  ; col
    lea rax, [rax + rax*2]      ; row*3 (lea as arithmetic)
    movzx ebx, byte [grid + rax + rcx]
    print_lit "grid[1][2]: "
    print_udec rbx
    print_nl

    ; disp-only RIP-relative load
    mov ebx, [numbers + 16]     ; numbers[4]
    print_lit "numbers[4]: "
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
sum:        150
x*y:        12
grid[1][2]: 6
numbers[4]: 50
```
`objdump -d -M intel build/addr` shows `lea rsi,[rip+0x2ff9]` for the first `lea` and `mov eax,DWORD PTR [rsi+rcx*4]` for the loop load.

## Encoding special cases (for the curious)
- `[rbp]` and `[r13]` have no encoding without a displacement; NASM emits `[rbp + 0]` with an 8-bit zero (one byte longer).
- `[rsp]` and `[r12]` as a base need a SIB byte (one byte longer).
- An address with an index but no base (`[rax*8 + disp]`) always carries a 32-bit displacement.
- The `fs:` and `gs:` segment prefixes add the thread-local-storage base: `mov rax, [fs:0]`. All other segments are flat (base 0) in 64-bit mode.

## See also
- [[Effective Addresses]]: NASM syntax, `rel`/`abs`, `default rel`
- [[LEA]]: address arithmetic
- [[MOV]], [[MOVZX]], [[Operand Sizes and Zero Extension]]
- [[JMP]]: indirect jumps and jump tables
- [[Sections and Data]], [[Structures and Alignment]]
