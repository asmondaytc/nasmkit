---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_operand

Get operand number `I` (from 0) of the last [[opts_parse]], or 0.

## Syntax
```nasm
opts_operand I
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `I` | the operand's number, 0 for the first | register, immediate, `qword [mem]` |

## Result
`rax` = address of the operand (a NUL-terminated string), or 0 if there are not that many (the compare is unsigned, so a negative `I` gives 0 too).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11 (like other library calls)
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; ops.asm - operands by number
%include "args.inc"
%include "opts.inc"

opts_begin options, "ops [-r] WORD..."
  opt_flag 'r', "reverse", reverse, "last word first"
opts_end

section .bss
reverse: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    mov rbx, rax                ; the count
    .if qword [reverse] == 0
        xor r12d, r12d
        .while r12 u< rbx
            opts_operand r12
            print "%s\n", rax
            inc r12
        .endw
    .else
        .while rbx != 0
            dec rbx
            opts_operand rbx
            print "%s\n", rax
        .endw
    .endif
    quit 0
```
```text
$ ./build/ops one two three
one
two
three
$ ./build/ops one -r two three
three
two
one
```

## Notes
- The same as `qword [rdx + 8*I]` with the array [[opts_parse]] returned; `nk_opts_count` and `nk_opts_list` hold the count and the array too.

## Under the hood
[[nk_opts_operand]]: a bounds check and one load. It touches only `rax`, but the macro documents the usual set.

## See also
- [[opts_parse]], [[arg]]
- [[opts.inc]]
