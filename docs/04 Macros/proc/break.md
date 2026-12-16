---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".break"]
macro: ".break"
---
# .break

Leave the innermost [[while|.while]] or [[repeat|.repeat]] loop now, or only when a condition holds.

## Syntax
```nasm
.break                  ; always
.break CONDITION        ; only if CONDITION is true
```
`CONDITION` follows the rules in [[if|.if]].

## Result
Execution continues after the loop's [[endw|.endw]] or [[until|.until]].

## Registers
- **Clobbers:** the flags (with a condition); nothing otherwise
- **Preserves:** every register

## Example
```nasm
; loop.asm - .while with .continue and .break
%include "proc.inc"
%include "io.inc"

section .text
global _start
_start:
    xor ebx, ebx
    .while rbx < 100
        inc rbx
        .continue rbx == 3      ; skip 3
        .break rbx > 6          ; stop after 6
        print_udec rbx
        print_lit " "
    .endw
    print_nl
    sys_exit 0
```
```text
1 2 4 5 6 
```

## Notes
- The condition can compare doubles: `.break xmm0 f> qword [limit]` (see [[if|.if]]).
- `.break CONDITION` is one `cmp` and one jump, cheaper and clearer than `.if CONDITION` / `.break` / `.endif`.
- It always targets the **innermost** loop, also from inside nested `.if` blocks. To leave an outer loop, set a flag variable and test it, or jump to a label of your own after the outer loop.
- Outside any loop the build stops: `fatal: .break outside a .while/.repeat loop`.

## See also
- [[continue|.continue]], [[while|.while]], [[repeat|.repeat]]
- [[if|.if]]: conditions in detail
- [[proc.inc]]
