---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".while"]
macro: ".while"
---
# .while

Repeat a block while a condition holds. The condition is tested **before** each pass, so the body may run zero times. The block ends with [[endw|.endw]].

## Syntax
```nasm
.while CONDITION
    ...
.endw
```
`CONDITION` follows the rules in [[if|.if]]: `LEFT OP RIGHT` with spaces around the operator, signed `< <= > >=`, unsigned `u< u<= u> u>=`, `== !=`, flag names, a single operand (`.while byte [rsi]`: until a zero byte), `&&` or `||`.

## Result
The body runs as long as the condition is true at the top of the loop. [[break|.break]] leaves the loop early; [[continue|.continue]] jumps back to the test.

## Registers
- **Clobbers:** the flags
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
- **The loop variable must survive the body.** Here it is `rbx`, which the print macros keep. A counter in `rcx` or `rax` would be overwritten by `print_udec` (see [[Clobbered Registers]]). Inside a [[proc]], a [[local]] is another safe place: `.while qword [i] < 10`.
- **A loop without a condition at the top:** `.while 1` emits no test, only the jump back at `.endw`; leave it with [[break|.break]] `COND` (or [[return]]). `apps/todo` reads its file this way:
  ```nasm
      .while 1
          lea rax, [cursor]
          next_line rax
          .break rax == 0             ; no more lines
          ...
      .endw
  ```
- A flag-name condition tests the flags as they are at the top of the loop, which is after the previous pass's last instruction.
- Loops nest; [[break|.break]] and [[continue|.continue]] act on the innermost one.
- **Doubles** work as in [[if|.if]]: `.while xmm0 f< qword [limit]` (left side an `xmm` register; with a NaN the condition is false, so the loop ends).
- `.while` without `.endw` inside a proc: `fatal: unclosed .while before endproc`.

## Under the hood
```nasm
    ; .while rbx < 100 / body / .endw  becomes:
    ; cont:
    ;     cmp rbx, 100
    ;     jge end
    ;     (body)
    ;     jmp cont
    ; end:
```
The labels are `..@nkloopN_cont` and `..@nkloopN_end`, numbered per loop in the whole file, so [[break|.break]] can find the right one from inside nested `.if` blocks.

## See also
- [[endw|.endw]], [[break|.break]], [[continue|.continue]]
- [[repeat|.repeat]]: test at the bottom (runs at least once)
- [[if|.if]]: conditions in detail
- [[proc.inc]]
