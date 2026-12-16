---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".endw"]
macro: ".endw"
---
# .endw

End a [[while|.while]] loop: jump back to the loop's test, and mark the place where the loop exits to.

## Syntax
```nasm
.while CONDITION
    ...
.endw
```

## Result
Emits `jmp` back to the condition and the exit label used by the condition and by [[break|.break]].

## Registers
- **Clobbers:** nothing
- **Preserves:** every register and the flags

## Example
```nasm
; strlen_loop.asm - .while on a byte, closed by .endw
%include "proc.inc"
%include "io.inc"

cstr text, "assembly"

section .text
global _start
_start:
    lea rsi, [text]
    xor ebx, ebx
    .while byte [rsi + rbx]     ; until the NUL byte
        inc rbx
    .endw
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
8
```

## Notes
- `.endw` must close the innermost open block. If an `.if` inside the loop is still open, the build stops: `fatal: .endw without a matching .while (or an unclosed .if inside it)`.

## See also
- [[while|.while]], [[break|.break]], [[continue|.continue]]
- [[proc.inc]]
