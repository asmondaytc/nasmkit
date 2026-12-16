---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".else"]
macro: ".else"
---
# .else

Start the block that runs when no [[if|.if]] or [[elseif|.elseif]] condition in the same block was true.

## Syntax
```nasm
.if CONDITION
    ...
.else
    ...                     ; runs when CONDITION is false
.endif
```

## Result
Exactly one of the two blocks runs.

## Registers
- **Clobbers:** nothing (it emits only a `jmp` and a label)
- **Preserves:** every register and the flags

## Example
```nasm
; parity.asm - .else
%include "proc.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, 7
    test rbx, 1
    .if !zero
        print_lit "7 is odd", 10
    .else
        print_lit "7 is even", 10
    .endif
    sys_exit 0
```
```text
7 is odd
```

## Notes
- At most one `.else` per block, after any `.elseif` lines.
- `.else` outside an `.if` block stops the build: `fatal: .else without a matching .if`.

## See also
- [[if|.if]], [[elseif|.elseif]], [[endif|.endif]]
- [[proc.inc]]
