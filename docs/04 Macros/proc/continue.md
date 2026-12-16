---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".continue"]
macro: ".continue"
---
# .continue

Skip the rest of this pass of the innermost loop, now or only when a condition holds.

## Syntax
```nasm
.continue               ; always
.continue CONDITION     ; only if CONDITION is true
```
`CONDITION` follows the rules in [[if|.if]].

## Result
- In a [[while|.while]] loop: jumps to the loop's condition at the top.
- In a [[repeat|.repeat]] loop: jumps to the [[until|.until]] test at the bottom.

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
`.continue rbx == 3` skips printing 3.

## Notes
- The condition can compare doubles: `.continue xmm0 f== qword [skip]` (see [[if|.if]]).
- **Update the loop variable before `.continue`**, as the example does with `inc rbx` at the top of the body. A `.continue` placed before the increment loops forever.
- It targets the innermost loop, also from inside nested `.if` blocks.
- Outside any loop the build stops: `fatal: .continue outside a .while/.repeat loop`.

## See also
- [[break|.break]], [[while|.while]], [[repeat|.repeat]]
- [[proc.inc]]
