---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".until"]
macro: ".until"
---
# .until

End a [[repeat|.repeat]] loop: test the condition, and go round again while it is **false**.

## Syntax
```nasm
.repeat
    ...
.until CONDITION
```
`CONDITION` follows the rules in [[if|.if]].

## Result
If `CONDITION` is false, execution jumps back to the top of the loop; if true, it continues after `.until`.

## Registers
- **Clobbers:** the flags
- **Preserves:** every register

## Example
```nasm
; countdown.asm - .repeat / .until
%include "proc.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, 5
    .repeat
        print_udec rbx
        print_lit " "
        dec rbx
    .until rbx == 0
    print_lit "liftoff", 10
    sys_exit 0
```
```text
5 4 3 2 1 liftoff
```

## Notes
- `COND` can compare doubles: `.until xmm0 f>= qword [target]` (see [[if|.if]]; a NaN makes the condition false, so the loop goes on).
- The sense is the opposite of [[while|.while]]: `.while` runs **while** true, `.until` stops **when** true.
- `.until` without an open `.repeat` (or with an `.if` still open inside it) stops the build: `fatal: .until without a matching .repeat (or an unclosed .if inside it)`.

## See also
- [[repeat|.repeat]], [[while|.while]], [[break|.break]], [[continue|.continue]]
- [[proc.inc]]
