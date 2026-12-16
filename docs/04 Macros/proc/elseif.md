---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".elseif"]
macro: ".elseif"
---
# .elseif

Test another condition when the [[if|.if]] (and every `.elseif` before it) was false. Any number of `.elseif` lines can follow one `.if`; the first true one runs, the rest are skipped. They must come before the [[else|.else]]: an `.elseif` after it could never run, so it stops assembly with `fatal: .elseif after .else: it could never run`.

## Syntax
```nasm
.if CONDITION
    ...
.elseif CONDITION
    ...
.endif
```
`CONDITION` follows exactly the rules in [[if|.if]]: `LEFT OP RIGHT` with spaces, signed `< <= > >=` and unsigned `u< u<= u> u>=`, `== !=`, flag names, a single operand, `&&` or `||`.

## Result
Of all the `.if` / `.elseif` blocks, at most one runs: the first whose condition is true. After it, execution continues after [[endif|.endif]].

## Registers
- **Clobbers:** the flags
- **Preserves:** every register

## Example
```nasm
; grade.asm - .if / .elseif / .else / .endif
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc grade, score
    .if qword [score] >= 90
        print_lit "A"
    .elseif qword [score] >= 75
        print_lit "B"
    .elseif qword [score] >= 50
        print_lit "C"
    .else
        print_lit "fail"
    .endif
    print_nl
endproc

_start:
    invoke grade, 95
    invoke grade, 80
    invoke grade, 50
    invoke grade, -3
    sys_exit 0
```
```text
A
B
C
fail
```

## Notes
- Order matters: test the most specific case first. `>= 50` before `>= 90` would catch every passing score.
- Each `.elseif` emits a `jmp` to the end of the block (for the branch before it) and its own `cmp` + jump.
- `.elseif` outside an `.if` block stops the build: `fatal: .elseif without a matching .if`.

## Under the hood
```nasm
    ; .if A / .elseif B / .else / .endif  becomes:
    ;     cmp ... A ...  ; jump to next0 if A is false
    ;     (A's block)
    ;     jmp end
    ; next0:
    ;     cmp ... B ...  ; jump to next1 if B is false
    ;     (B's block)
    ;     jmp end
    ; next1:
    ;     (the .else block)
    ; next2: end:
```

## See also
- [[if|.if]]: conditions in detail
- [[else|.else]], [[endif|.endif]]
- [[proc.inc]]
