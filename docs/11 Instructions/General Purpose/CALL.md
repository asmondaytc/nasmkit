---
tags: [instruction, group/control-flow]
---
# CALL

Call a procedure: push the address of the next instruction (the *return address*) onto the stack, then jump to the target. The matching [[RET]] pops that address and jumps back.

**Forms:** `call rel32` · `call r64` · `call m64` · **Extension:** base

## Operation
```text
rsp = rsp - 8
qword [rsp] = address of the instruction after the call
rip = target          ; rel32: next + sign_extend(disp32); r64/m64: the value
```

| Form | Encoding | Note |
|---|---|---|
| `call func` | `E8 cd` (5 bytes) | ±2 GiB from the next instruction |
| `call rax` | `FF D0` (`FF /2`) | function pointer in a register |
| `call [rax+8]` | `FF 50 08` | function pointer in memory (a vtable slot, a GOT entry) |

There is no short (rel8) `call`. There is no conditional call: use [[Jcc]] to skip it.

## Flags
Not affected.

## Examples
```nasm
section .text
    call square             ; pushes the return address, jumps
    ; ... continues here after ret, with rax = 49

square:                     ; rdi in, rax out
    mov rax, rdi
    imul rax, rdi
    ret
```

Inside the callee, `[rsp]` holds the return address. Checked on this machine: right after `call show_ret`, `[rsp]` equals the address of the label that follows the `call`.

```nasm
    call [vtable + 8]       ; indirect: calls the function whose address is stored there
    call rax                ; indirect: function pointer in rax
```

## Notes
- **Stack alignment.** The System V ABI requires `rsp` to be a multiple of 16 *immediately before* a `call` to a C function. The `call` then pushes 8 bytes, so on entry to any function `rsp` is 8 bytes off a multiple of 16. This is why a function that calls others usually starts with `push rbp` or `sub rsp, 8` (+16·n). [[ccall]] does the alignment for you. Details in [[Stack Alignment]].
- **Registers.** `call` itself changes only `rsp` and `rip`. What the callee may destroy is a convention, not hardware: see [[Registers and Calling Conventions]] and [[Clobbered Registers]].
- **Calling C library functions** from nasmkit programs: use [[ccall]], which sets `al` for variadic functions and aligns the stack. With `gcc -no-pie` linking, `call printf` works directly; see [[Building with nkbuild#Linking rules]].
- **Return-stack prediction.** The CPU predicts `ret` targets with a small return stack buffer. Matching every `call` with a `ret` keeps it accurate; using `call` to get the current address (`call .next` / `.next: pop rax`) unbalances it. In 64-bit code use `lea rax, [rel $]` for that instead.
- `call` to a misaligned stack works at the hardware level; it is SSE instructions inside the callee (such as `movaps` to the stack in libc) that fault with `SIGSEGV`.

## See also
- [[RET]]: the other half
- [[PUSH]], [[POP]]: the same stack
- [[ENTER]], [[LEAVE]]: stack frames
- [[JMP]]: one-way jump; tail calls
- [[Stack Alignment]], [[Registers and Calling Conventions]]
- [[ccall]], [[cfunc]], [[cret]]
- [[invoke]] / [[proc]]: nasmkit's way to write and call functions with named arguments
