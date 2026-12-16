---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".endif"]
macro: ".endif"
---
# .endif

End an [[if|.if]] block. Every `.if` needs exactly one `.endif`.

## Syntax
```nasm
.if CONDITION
    ...
.endif
```

## Result
Defines the labels the block's jumps go to, and closes the block (pops its context from NASM's context stack).

## Registers
- **Clobbers:** nothing (it emits only labels)
- **Preserves:** every register and the flags

## Example
```nasm
; clamp.asm - two independent .if blocks, each closed by .endif
%include "proc.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, 250
    .if rbx > 100
        mov rbx, 100
    .endif
    .if rbx < 0
        xor ebx, ebx
    .endif
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
100
```

## Notes
- `.endif` without an open `.if` stops the build: `fatal: .endif without a matching .if`.
- A missing `.endif` inside a [[proc]] is reported at `endproc` (`fatal: unclosed .if before endproc`); a missing `.endif` around a loop's end is reported by [[endw|.endw]] or [[until|.until]].
- Blocks nest freely: an `.if` inside an `.if`, or inside a [[while|.while]], each closed by its own `.endif`.

## See also
- [[if|.if]], [[elseif|.elseif]], [[else|.else]]
- [[Context Stack]]: the NASM feature that pairs `.if` with `.endif`
- [[proc.inc]]
