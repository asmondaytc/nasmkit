---
tags: [macro, layer/proc]
layer: "[[proc.inc]]"
---
# uses

Save registers that a [[proc]] changes but must give back to its caller. They are pushed where `uses` appears and popped, in reverse order, on every exit.

## Syntax
```nasm
proc NAME, ...
    uses REG [, REG, ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `REG` | a register to save | 64-bit register names: `rbx`, `r12`, `r13`, `r14`, `r15` |

## Result
`push REG` for each, now; `pop` in reverse order at [[endproc]] (which every [[return]] reaches).

## Registers
- **Clobbers:** `rsp` (8 bytes per register, until the exit)
- **Preserves:** the listed registers, for the caller

## Example
`digits.asm` in [[repeat|.repeat]] declares `uses rbx` in `show`, because `show` keeps a value in `rbx` across the print macros. Without that line:

```nasm
; forgot_uses.asm - digits.asm (see .repeat) without "uses rbx" in show: crashes
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc count_digits, value
    mov rax, [value]
    xor ecx, ecx                ; digit count
    mov r8, 10
    .repeat                     ; at least one digit, even for 0
        xor edx, edx
        div r8
        inc rcx
    .until rax == 0
    return rcx
endproc

proc show, value
    invoke count_digits, [value]
    mov rbx, rax                ; print_* clobber rax
    print_udec qword [value]
    print_lit " has "
    print_udec rbx
    print_lit " digit(s)", 10
endproc

_start:
    invoke show, 0
    invoke show, 7
    invoke show, 1234567
    sys_exit 0
```
```text
$ ./build/forgot_uses
0 has 1 digit(s)
Segmentation fault         ./build/forgot_uses
```

(The second line is printed by the shell; exit status 139.)

## Notes
- **Which registers:** exactly the callee-saved ones you change: `rbx`, `r12`, `r13`, `r14`, `r15` (`rbp` and `rsp` are handled by [[proc]]). The others (`rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`) the caller already expects to lose. See [[Registers and Calling Conventions]].
- **Forgetting it crashes the caller, not the proc.** In the example above, `show` changes `rbx` without saving it. `invoke` (like [[ccall]]) keeps the caller's stack pointer in `rbx` across the call, so when `show` returns, the caller restores a garbage `rsp` and dies at the next instruction. This is the C rule; C code calling your proc would break the same way.
- Put `uses` first in the proc, before any code that pushes. Several `uses` lines add up.
- Only 64-bit registers: `uses ebx` stops with `nasmkit macro argument ebx is not 64 bits: ...`.
- Outside a proc: `fatal: uses outside a proc`.

## See also
- [[proc]], [[endproc]], [[return]]
- [[Clobbered Registers]], [[Registers and Calling Conventions]]
- [[cfunc]]: saves all of `rbx`, `r12`–`r15` unconditionally
- [[proc.inc]]
