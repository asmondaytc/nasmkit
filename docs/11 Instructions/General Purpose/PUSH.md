---
tags: [instruction, group/stack]
---
# PUSH

Decrement `rsp` and store a value at the new top of the stack. In 64-bit mode a push is 8 bytes (or 2 bytes with a `word` size); **32-bit pushes do not exist**.

**Forms:** `push r64` · `push r16` · `push m64` · `push m16` · `push imm8` · `push imm32` · `push word imm16` · `push fs` / `push gs` · **Extension:** base

## Operation
```text
64-bit:  rsp = rsp - 8;  qword [rsp] = source       ; imm8/imm32 are sign-extended to 64 bits
16-bit:  rsp = rsp - 2;  word  [rsp] = source
```
`push rsp` stores the value `rsp` had *before* the instruction.

| Written | Encoding | Pushes |
|---|---|---|
| `push rax` | `50` | rax |
| `push r12` | `41 54` | r12 |
| `push qword [rax]` | `FF 30` | 8 bytes from memory |
| `push 1` | `6A 01` | 0x0000000000000001 |
| `push -1` | `6A FF` | 0xFFFFFFFFFFFFFFFF |
| `push 1000` | `68 E8 03 00 00` | 0x00000000000003E8 |
| `push word 5` | `66 6A 05` | 2 bytes; `rsp` moves by 2 |

## Flags
Not affected.

## Examples
```nasm
    push rbx                ; save a callee-saved register
    push r12
    ; ... use rbx and r12 ...
    pop r12                 ; restore in reverse order
    pop rbx
```

Immediates are **sign-extended** from 32 bits. Checked on this machine:
```nasm
    push -1
    pop rbx                 ; rbx = 0xffffffffffffffff
    push 0x7fffffff
    pop rbx                 ; rbx = 0x7fffffff
```
`push 0x80000000` does **not** push 0x80000000: NASM warns `signed dword exceeds bounds` and the CPU pushes 0xFFFFFFFF80000000. To push a value above 0x7FFFFFFF, go through a register: `mov eax, 0x80000000` / `push rax`.

## Notes
- **`push eax` is invalid in 64-bit mode.** NASM: `error: instruction not valid with 32-bit operand size`. The same goes for `push dword 5` and `pop ecx`. `pushad`/`popad` were removed from 64-bit mode (`instruction not supported in 64-bit mode`). Push the 64-bit register: `push rax`.
- **16-bit pushes** work but misalign the stack by 2. Avoid them unless you know why you need them.
- **Stack alignment.** Every push moves `rsp` by 8. An odd number of pushes before a `call` to C leaves the stack misaligned. See [[Stack Alignment]].
- `push` does not check for stack overflow; the guard page below the stack produces `SIGSEGV` if you run off the end (default stack limit 8 MiB, `ulimit -s`).
- Pushing many registers at function entry and popping them at exit is the normal way to preserve callee-saved registers (`rbx`, `rbp`, `r12`–`r15`). See [[Registers and Calling Conventions]].
- nasmkit macros pass their arguments by pushing them and popping into the target registers; that is why `rsp`-relative operands cannot be macro arguments. See [[How Macro Arguments Are Passed]].
- `sub rsp, N` followed by `mov [rsp+…], …` stores is what compilers use for locals and outgoing arguments. Pushes are cheap too: modern CPUs handle the `rsp` updates of push/pop in a dedicated "stack engine".

## See also
- [[POP]]
- [[PUSHF]]: push the flags
- [[CALL]]: pushes the return address
- [[ENTER]], [[LEAVE]]
- [[Stack Alignment]], [[How Macro Arguments Are Passed]]
