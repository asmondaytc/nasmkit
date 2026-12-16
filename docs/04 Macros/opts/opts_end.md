---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_end

End the table that [[opts_begin]] started.

## Syntax
```nasm
opts_end
```

## Result
The table's end marker; the settings not given get their defaults: mode [[opts_mode|OPTS_PERMUTE]], any number of operands, exit status 2, no version, no epilog.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
The smallest useful table: no options of its own, only the automatic `-h`. It still checks that there are no unknown options.
```nasm
; noopts.asm - a program without options still gets -h and checks
%include "args.inc"
%include "opts.inc"

opts_begin options, "noopts [FILE...]", "Print the arguments that are not options."
opts_end

section .text
global _start
_start:
    args_init
    opts_parse options          ; rax = count, rdx = the array
    mov rbx, rdx
    .while qword [rbx] != 0     ; the array ends with a 0
        print "%s\n", qword [rbx]
        add rbx, 8
    .endw
    quit 0
```
```text
$ ./build/noopts one two -- -three
one
two
-three
$ ./build/noopts -h
usage: noopts [FILE...]
Print the arguments that are not options.

Options:
  -h, --help  show this help and exit
$ ./build/noopts --frobnicate
noopts: unknown option --frobnicate
usage: noopts [FILE...]   (noopts -h: help)
```

## Notes
- Every [[opts_begin]] needs its `opts_end`; a missing one is reported by NASM at the end of the file ("`%push` without matching `%pop`").

## Under the hood
Writes the end entry (kind 0) and defines the header's `mode`, `min`, `max`, `status`, `version` and `epilog` symbols (and the [[opt_optional]] symbols of the last option, 0 if it had none), checks that a table with [[opts_command]] lines has no [[opts_operands]] and is not `OPTS_OPERANDS_FIRST`, then `%pop`s the context.

## See also
- [[opts_begin]]
- [[opts.inc]]
