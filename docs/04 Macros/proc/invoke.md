---
tags: [macro, layer/proc]
layer: "[[proc.inc]]"
---
# invoke

Call a [[proc]], or any function that follows the C calling convention, with up to six arguments.

## Syntax
```nasm
invoke FUNC [, ARG1, ... ARG6]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FUNC` | what to call | a label (a proc, a C function declared `extern`), or a register holding an address |
| `ARG1`…`ARG6` | arguments, loaded into `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` | 64-bit register, immediate (signed 32-bit), label, `qword [mem]`, a proc's argument or local name (`[count]`) |

## Result
The function's result in `rax`.

## Registers
- **Clobbers:** `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`, the flags (the C rules), plus whatever a badly behaved callee changes
- **Preserves:** `rbx`, `rbp`, `r12`–`r15` (if the callee follows the C rules, which a [[proc]] with correct [[uses]] does)

## Example
```nasm
; six.asm - invoke with six arguments, in any registers
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc weighted, a, b, c, d, e, f      ; a*1 + b*2 + ... + f*6
    mov rax, [a]
    mov rdx, [b]
    lea rax, [rax + rdx*2]
    imul rdx, [c], 3
    add rax, rdx
    mov rdx, [d]
    lea rax, [rax + rdx*4]
    imul rdx, [e], 5
    add rax, rdx
    imul rdx, [f], 6
    add rax, rdx
endproc

_start:
    mov rsi, 1
    mov rdi, 2
    invoke weighted, rsi, rdi, 3, 4, 5, 6   ; any registers, any order
    print_udec rax
    print_nl
    sys_exit 0
```
```text
91
```

## Notes
- `invoke` **is** [[ccall]]: it aligns the stack to 16 bytes and sets `al` = 0, so it is also the right way to call C functions, variadic ones included. The two names exist so code reads naturally: `invoke` for your procs, `ccall` for C.
- Arguments go through the stack (push all, pop into the registers), so they may come from any registers in any order: `invoke weighted, rsi, rdi, ...` above passes `rsi` as the first argument. See [[How Macro Arguments Are Passed]].
- All nasmkit argument checks apply: narrow registers (`eax`), `byte`/`word`/`dword` memory, immediates that do not fit 32 bits and anything using `rsp` stop the build with a message.
- More than 6 arguments, or `double` arguments: use [[ccallf]] for doubles; more than 6 integers need a manual call.
- The callee must preserve `rbx`, `rbp` and `r12`–`r15` (a proc does that with [[uses]]); the caller relies on them. See [[uses]] for what happens otherwise. `invoke` itself keeps the stack pointer on the stack, not in a register.

## See also
- [[proc]], [[return]], [[ccall]], [[ccallf]]
- [[Registers and Calling Conventions]], [[Stack Alignment]]
- [[proc.inc]]
