---
tags: [instruction, group/stack]
---
# POP

Load the value at the top of the stack into a register or memory, then increment `rsp`. In 64-bit mode a pop is 8 bytes (or 2 with a `word` size); 32-bit pops do not exist.

**Forms:** `pop r64` · `pop r16` · `pop m64` · `pop m16` · `pop fs` / `pop gs` · **Extension:** base

## Operation
```text
64-bit:  dest = qword [rsp];  rsp = rsp + 8
16-bit:  dest = word  [rsp];  rsp = rsp + 2
```
`pop rsp` loads `rsp` from the stack (the increment is lost). A memory destination that uses `rsp` is computed *after* the increment: checked on this machine, `pop qword [rsp]` stores the popped value one slot higher than the old top.

| Written | Encoding |
|---|---|
| `pop rax` | `58` |
| `pop r12` | `41 5C` |
| `pop qword [rax]` | `8F 00` |

## Flags
Not affected. (Use [[PUSHF|POPF]] to load the flags.)

## Examples
```nasm
    push rdi                ; save around a call that clobbers it
    call helper
    pop rdi

    pop rax                 ; discard the top of the stack ...
    add rsp, 8              ; ... or skip it without touching a register
```

At `_start` the stack holds `argc`, then the `argv` pointers:
```nasm
_start:
    pop rbx                 ; rbx = argc
    mov rsi, [rsp]          ; rsi = argv[0]
```
See [[Recipe - Process Command-Line Arguments]] and [[Program Entry - _start vs main]].

## Notes
- **`pop ecx` is invalid in 64-bit mode** (`instruction not valid with 32-bit operand size`). Pop the 64-bit register.
- Pops must mirror pushes in reverse order. A missing pop makes the next [[RET]] jump to the pushed value.
- `pop` from an empty stack is not detected by the hardware; you read whatever is above. At `_start` that is the argument and environment area, so mistakes there are silent.
- Popping into a segment register other than `fs`/`gs` is invalid in 64-bit mode. `pop fs`/`pop gs` exist but have no use in a Linux program: the thread-local-storage base lives in `fs` and belongs to libc.

## See also
- [[PUSH]]
- [[PUSHF]] (POPF)
- [[RET]], [[LEAVE]]
- [[Stack Alignment]]
