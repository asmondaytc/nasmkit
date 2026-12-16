---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_epilog

Text that the help prints after the list of options: exit status, environment variables, examples. Only inside a table.

## Syntax
```nasm
opts_epilog TEXT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TEXT` | the text; a newline is added if it has none | a string; backquotes for `\n` |

## Result
The help ends with an empty line and `TEXT`.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; epi.asm - text after the options
%include "args.inc"
%include "opts.inc"

opts_begin options, "epi [options] FILE", "Look at FILE."
  opts_epilog `Exit status: 0 fine, 1 not fine, 2 a usage mistake.\nNO_COLOR set: no colors.`
  opt_flag 'q', "quiet", quiet, "print nothing"
opts_end

section .bss
quiet: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    quit 0
```
```text
$ ./build/epi -h
usage: epi [options] FILE
Look at FILE.

Options:
  -q, --quiet  print nothing
  -h, --help   show this help and exit

Exit status: 0 fine, 1 not fine, 2 a usage mistake.
NO_COLOR set: no colors.
```

## Notes
- The description ([[opts_begin]]'s third argument) goes before the options, the epilog after them.

## Under the hood
Stored as a pointer in the header (`NkOpts.epilog`) and printed by [[opts_help]].

## See also
- [[opts_begin]], [[opts_help]]
- [[opts.inc]]
