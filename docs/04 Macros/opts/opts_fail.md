---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_fail

Report a usage mistake that the table cannot see (an empty text, a missing file name) in the same form as [[opts_parse]] does, and exit.

## Syntax
```nasm
opts_fail FMT [, arg ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FMT` | the message, with conversions as in [[print]] (`%s`, `%d` ...) | a string literal or label |
| `arg` | values for the conversions (up to 10) | as for [[print]]: register, immediate, label, `qword [mem]` |

## Result
Does not return: `PROGRAM: message` and the usage line on stderr, exit 2 (or [[opts_status]]).

## Registers
- **Clobbers:** nothing that matters: it does not return. The arguments may be in any register: `opts_fail` keeps them all while it prints `PROGRAM: `.
- **Preserves:** — (the program ends)

## Example
```nasm
; rep.asm - a check after opts_parse
%include "args.inc"
%include "opts.inc"

opts_begin options, "rep [options] TEXT"
  opts_operands 1, 1
  opt_number 'n', "times", count, "N", "print TEXT N times (default 2)"
opts_end

section .data
count: dq 2

section .text
global _start
_start:
    args_init
    opts_parse options
    mov rbx, [rdx]              ; TEXT
    .if byte [rbx] == 0
        opts_fail "the text is empty"
    .endif
    .if qword [count] > 5
        opts_fail "%d times '%s' is too much (5 at most)", qword [count], rbx
    .endif
    .while qword [count] > 0
        print "%s\n", rbx
        dec qword [count]
    .endw
    quit 0
```
```text
$ ./build/rep -n 3 hey
hey
hey
hey
$ ./build/rep ''
rep: the text is empty
usage: rep [options] TEXT   (rep -h: help)
$ ./build/rep -n 9 hey
rep: 9 times 'hey' is too much (5 at most)
usage: rep [options] TEXT   (rep -h: help)
```

## Notes
- Use it only after [[opts_parse]]: it takes the program name, the usage line and the exit status from the table that was parsed last.
- For a mistake that is not about how the program was called (a file that cannot be read), print your own message instead: the usage line would not help there.

## Under the hood
Three steps: `nk_opts_fail_begin` (saves every scratch register, prints `PROGRAM: `), [[eprint]] with your arguments, `nk_opts_fail_end` (newline, usage line, [[quit]]).

## See also
- [[opts_parse]], [[opts_status]], [[fail]]
- [[opts.inc]]
