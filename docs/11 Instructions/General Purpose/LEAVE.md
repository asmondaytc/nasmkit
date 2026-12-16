---
tags: [instruction, group/stack]
---
# LEAVE

Tear down a stack frame: `mov rsp, rbp` then `pop rbp`. Undoes [[ENTER]] or the `push rbp` / `mov rbp, rsp` prologue, however much the function pushed or reserved in between.

**Forms:** `leave` (`C9`) · **Extension:** base

## Operation
```text
rsp = rbp
rbp = qword [rsp]
rsp = rsp + 8
```

## Flags
Not affected.

## Examples
```nasm
func:
    push rbp
    mov rbp, rsp
    sub rsp, 48             ; locals
    push rbx                ; anything else pushed ...
    ; ...
    mov rbx, [rbp-56]       ; ... restore what must be restored by address
    leave                   ; rsp = rbp, pop rbp: all locals gone at once
    ret
```

## Notes
- `leave` is fast (a couple of micro-ops) and is what GCC and Clang emit; unlike `enter`, use it freely.
- It throws away everything between `rbp` and `rsp`, including saved registers. Pop callee-saved registers *before* `leave`, or reload them from their `rbp`-relative slots.
- It requires `rbp` to still point at the saved `rbp`. If the function changed `rbp`, `leave` returns into garbage.
- [[cret]] ends a [[cfunc]] function by popping the saved registers and `rbp`, then `ret`. It does not use `leave`, so `rsp` must be back where `cfunc` left it (undo your own `sub rsp`/pushes first).

## See also
- [[ENTER]], [[RET]], [[POP]]
- [[Stack Alignment]]
- [[Debugging with edb and gdb]]: frames and backtraces rely on the `rbp` chain
- [[endproc]]: nasmkit's epilogue ends with `leave` / `ret`
