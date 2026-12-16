---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_operands

How many operands (the arguments that are not options) the program takes. [[opts_parse]] checks it. Only inside a table.

## Syntax
```nasm
opts_operands MIN, MAX
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MIN` | at least this many | a number |
| `MAX` | at most this many; -1: no limit | a number |

## Result
Fewer than `MIN`: `PROGRAM: missing operand`; more than `MAX`: `PROGRAM: extra operand 'X'` (the first one too many), each with the usage line, exit 2. Without `opts_operands`: 0 to any number.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; cpy.asm - exactly two operands
%include "args.inc"
%include "opts.inc"

opts_begin options, "cpy [options] SOURCE DEST", "Pretend to copy SOURCE to DEST."
  opts_operands 2, 2
  opt_flag 'v', "verbose", verbose, "say what is done"
opts_end

section .bss
verbose: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    mov rbx, rdx
    print "copy %s to %s\n", qword [rbx], qword [rbx + 8]
    quit 0
```
```text
$ ./build/cpy a b -v
copy a to b
$ ./build/cpy a
cpy: missing operand
usage: cpy [options] SOURCE DEST   (cpy -h: help)
$ ./build/cpy a b c
cpy: extra operand 'c'
usage: cpy [options] SOURCE DEST   (cpy -h: help)
```

## Notes
- Checks that depend on more than the count (an operand must be a number, a file must exist) go after [[opts_parse]], with [[opts_fail]] for the same kind of message.

## Under the hood
`MIN` and `MAX` are the header's `min` and `max` qwords; [[opts_parse]] compares them with the count at the end, after all options were read (so `-h` still works without operands).

## See also
- [[opts_parse]], [[opts_operand]], [[opts_fail]]
- [[opts.inc]]
