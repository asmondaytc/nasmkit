---
tags: [instruction, group/control-flow]
---
# JMP

Unconditional jump: continue execution at another address. The target is either encoded in the instruction (a relative displacement) or taken from a register or memory (an indirect jump).

**Forms:** `jmp rel8` (short) · `jmp rel32` (near) · `jmp r64` · `jmp m64` · **Extension:** base

## Operation
```text
direct:    rip = address of next instruction + sign_extend(displacement)
indirect:  rip = r64           or   rip = qword [m64]
```
No stack activity, no return address: `jmp` is a one-way transfer. Use [[CALL]] if you want to come back.

| Form | Encoding | Reach |
|---|---|---|
| `jmp short label` | `EB cb` (2 bytes) | −128 … +127 bytes from the next instruction |
| `jmp label` (near) | `E9 cd` (5 bytes) | ±2 GiB |
| `jmp rax` | `FF E0` (`FF /4`) | any 64-bit address in the register |
| `jmp [rax]`, `jmp [table + rbx*8]` | `FF /4` with a memory operand | any address stored in memory |

NASM picks the short form by itself when the target is close enough, even if you write `jmp near label` (NASM's optimiser is on by default; `-O0` turns it off). `jmp short label` to a target that is too far is an error: `short jump is out of range`.

Far jumps (`jmp far`, with a segment selector) exist but are of no use in a Linux user program.

## Flags
Not affected.

## Examples
```nasm
    jmp  .done                  ; direct: EB xx or E9 xx xx xx xx
    jmp  rax                    ; indirect through a register: FF E0
    jmp  [handlers + rbx*8]     ; indirect through memory: FF 24 DD <disp32>
```

### A jump table
A `switch` on a small integer is a table of addresses and one indirect jump. Check the range first: an index outside the table jumps to garbage.

```nasm
; jumptable.asm - dispatch on a small integer with an indirect jmp
%include "io.inc"

section .rodata
handlers:                       ; one 8-byte address per case
    dq op_add, op_sub, op_mul

section .text
global _start
_start:
    xor ebx, ebx                ; ebx = operation number: 0, 1, 2, 3
next_op:
    mov eax, 7                  ; operands: 7 and 5
    mov ecx, 5
    cmp ebx, 2                  ; unsigned compare = range check
    ja  op_default              ; above 2 -> default case
    jmp [handlers + rbx*8]      ; load the address from the table and jump

op_add:
    add eax, ecx
    jmp show
op_sub:
    sub eax, ecx
    jmp show
op_mul:
    imul eax, ecx
    jmp show
op_default:
    mov rax, -1
show:
    print_sdec rax
    print_nl
    inc ebx
    cmp ebx, 4
    jb  next_op
    sys_exit 0
```
```text
12
2
35
-1
```

The unsigned `ja` handles negative indexes too: as an unsigned number, −1 is huge. See [[Condition Codes]].

## Notes
- **RIP-relative cannot have an index.** `[handlers + rbx*8]` is encoded with an absolute 32-bit address (relocation `R_X86_64_32S`), even under `default rel`. That works because nasmkit links non-PIE (see [[Building with nkbuild#Linking rules]]). In position-independent code, load the table address first: `lea rdx, [rel handlers]` then `jmp [rdx + rbx*8]`. See [[Addressing Modes]].
- **Labels in `dq`.** Local labels (`.add`) belong to the last non-local label, so in a table in another section write the full name (`_start.add`) or use global-style labels as above.
- **Tail calls.** `jmp func` at the end of a function, in place of `call func` / `ret`, lets `func` return straight to your caller. The stack must look exactly as it did on entry. See [[Stack Alignment]].
- **Indirect jumps and branch prediction.** Modern CPUs predict indirect targets from history; a jump table with an unpredictable index costs a misprediction (typically 15–20 cycles on recent cores). See [[Instruction Performance Basics]].
- `jmp` to a register holding a non-code address gives `SIGSEGV` with `rip` set to that address; gdb then shows `?? ()` for the frame. Check `info registers rip`.
- Programs built with CET indirect-branch tracking need `endbr64` at indirect-jump targets. nasmkit programs do not enable IBT, so you do not need it.

## See also
- [[Jcc]]: conditional jumps
- [[CALL]], [[RET]]: jump and come back
- [[LOOP]], [[JRCXZ]]: counter-based jumps
- [[Addressing Modes]], [[Effective Addresses]]
- [[Labels and Symbols]]: local `.labels`
- [[x86-64 Instruction Set]]
