---
tags: [instruction, group/control-flow]
---
# RET

Return from a procedure: pop the return address that [[CALL]] pushed and jump to it. `ret imm16` also removes `imm16` more bytes from the stack after popping.

**Forms:** `ret` (`C3`) · `ret imm16` (`C2 iw`) · **Extension:** base

## Operation
```text
rip = qword [rsp]
rsp = rsp + 8
rsp = rsp + imm16          ; ret imm16 only (zero-extended 16-bit count)
```

## Flags
Not affected.

## Examples
```nasm
square:
    mov rax, rdi
    imul rax, rdi
    ret                     ; back to the instruction after the call
```

`ret imm16` is the "callee pops the arguments" convention (Windows 32-bit `stdcall`, Pascal). The caller pushes two arguments, the callee removes them:

```nasm
    push 111                ; argument 2
    push 222                ; argument 1
    call f_ret16            ; after return, rsp is back where it was before the pushes
    ; ...

f_ret16:
    mov r12, [rsp+8]        ; r12 = 222 (first argument, above the return address)
    ret 16                  ; pop return address, then rsp += 16
```

Checked on this machine: `rsp` after the call equals `rsp` before the two pushes, and `r12` = `0xde` (222).

## Notes
- **`ret` uses whatever is at `[rsp]`.** If a function pushes something and forgets to pop it, `ret` jumps to that value and the program dies with `SIGSEGV`, usually with a meaningless `rip`. In gdb, `x/gx $rsp` just before the `ret` shows where it will go.
- **Linux and System V do not use `ret imm16`**: the caller cleans up its own stack arguments (rare in 64-bit code anyway, since the first six integer arguments travel in registers).
- `ret imm16` with a value that does not fit 16 bits: NASM warns `word exceeds bounds` and truncates. `ret -1` is assembled as `ret 0xffff`.
- **Return from `_start`?** No: `_start` has no return address (`[rsp]` is `argc`). End the program with [[sys_exit]]. See [[Program Entry - _start vs main]].
- `ret` from `main` returns to the C runtime, which calls `exit` with `eax` as the status.
- **AMD's `rep ret`** (`F3 C3`) was a workaround for a branch predictor quirk on old AMD K8/K10 cores; compilers once emitted it. It behaves exactly like `ret`. You do not need it.
- Far returns (`retf`) and `iretq` (return from interrupt) pop a code-segment selector as well; they are for kernels and mode switches, not for user programs.

## See also
- [[CALL]]
- [[LEAVE]]: undo a stack frame before `ret`
- [[POP]]
- [[Stack Alignment]]
- [[cfunc]], [[cret]]: function prologue/epilogue macros
- [[return]] / [[endproc]]: how a nasmkit [[proc]] returns
