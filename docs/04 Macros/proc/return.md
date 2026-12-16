---
tags: [macro, layer/proc]
layer: "[[proc.inc]]"
---
# return

Leave the current [[proc]] now, optionally setting the return value in `rax` first.

## Syntax
```nasm
return              ; rax unchanged
return VALUE        ; rax = VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | the result | register, immediate, label, memory: `[count]`, `qword [rbx]` |

## Result
`mov rax, VALUE` (unless `VALUE` is `rax` itself, or absent), then a jump to the proc's exit path in [[endproc]], which restores [[uses]] registers and returns.

## Registers
- **Clobbers:** `rax` (when a value is given)
- **Preserves:** every other register

## Example
```nasm
; retdemo.asm - return with and without a value
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc abs_value, n
    mov rax, [n]
    .if rax >= 0
        return                  ; rax already holds the answer
    .endif
    neg rax
    return rax                  ; "return rax" emits no extra mov
endproc

proc clamp, n, lo, hi
    mov rax, [n]
    .if rax < [lo]
        return [lo]
    .elseif rax > [hi]
        return [hi]
    .endif
endproc                         ; falling off the end returns rax as it is

_start:
    invoke abs_value, -42
    print_udec rax
    print_nl
    invoke clamp, 150, 0, 100
    print_udec rax
    print_nl
    invoke clamp, 37, 0, 100
    print_udec rax
    print_nl
    sys_exit 0
```
```text
42
100
37
```

## Notes
- `return rax` emits only the jump; so does `return` with no value. In `abs_value`, the code is:
  ```text
  cmp    rax,0x0
  jl     ..end            ; .if rax >= 0
  jmp    ..@nkproc1_exit  ; return
  ..end:
  neg    rax
  jmp    ..@nkproc1_exit  ; return rax
  ..@nkproc1_exit:
  leave
  ret
  ```
- `return` works from anywhere in the proc, also from inside nested `.if` and loop blocks.
- Without a `return`, a proc returns when execution reaches [[endproc]], with whatever is in `rax`.
- A 32-bit result is fine in `rax`: `return 1` sets all of `rax`. C callers that expect an `int` read `eax`.
- Outside a proc: `fatal: return outside a proc`.

## See also
- [[proc]], [[endproc]], [[invoke]]
- [[proc.inc]]
