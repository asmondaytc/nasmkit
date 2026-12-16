---
tags: [instruction, group/stack]
---
# ENTER

Create a stack frame: push `rbp`, point `rbp` at the saved value, and reserve space for local variables. The second operand supports nested-procedure display frames (Pascal); it is almost always 0.

**Forms:** `enter imm16, imm8` (`C8 iw ib`) · **Extension:** base

## Operation
For `enter size, 0` (the only form you will use):
```text
push rbp
rbp = rsp
rsp = rsp - size          ; size is 16 bits: at most 65535 bytes
```
With nesting level L > 0, `enter` also copies L−1 frame pointers from the old frame and pushes the new `rbp`, building a "display" for nested scopes.

## Flags
Not affected.

## Examples
```nasm
f_enter:
    enter 32, 0             ; push rbp / mov rbp, rsp / sub rsp, 32
    ; locals: [rbp-8], [rbp-16], [rbp-24], [rbp-32]
    ; saved rbp at [rbp], return address at [rbp+8]
    leave
    ret
```
Checked on this machine: inside the function `rbp − rsp` = 32 and `[rbp]` holds the caller's `rbp`.

## Notes
- **Slow.** `enter` is microcoded and slower than the three instructions it replaces (Agner Fog lists more than 10 micro-ops on recent Intel cores). Compilers emit `push rbp` / `mov rbp, rsp` / `sub rsp, N` instead. [[LEAVE]] does not have this problem and is used everywhere.
- The size is 16 bits. `enter 70000, 0` makes NASM warn `word exceeds bounds` and truncates.
- **Alignment.** On entry `rsp ≡ 8 (mod 16)`; `enter N, 0` pushes 8 more, so `rsp` is 16-aligned after it if `N` is a multiple of 16. See [[Stack Alignment]].
- [[cfunc]] builds the same frame (plus saving callee-saved registers) for functions called from C.

## See also
- [[LEAVE]]: the matching teardown
- [[PUSH]], [[POP]], [[CALL]], [[RET]]
- [[Stack Alignment]]
- [[proc]]: nasmkit's prologue uses `push rbp` / `mov rbp, rsp` / `sub rsp, N` instead of `enter`
