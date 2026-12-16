---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_count

An option without a value that counts how often it is given (`-v`, `-vv`, `-vvv`). Only inside a table.

## Syntax
```nasm
opt_count S, L, VAR, HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `VAR` | the qword it adds 1 to | a label |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |

## Result
`qword [VAR]` + 1 for each time the option is given.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; loud.asm - -v, -vv, -vvv
%include "args.inc"
%include "opts.inc"

opts_begin options, "loud [options]"
  opt_count 'v', "verbose", verbose, "more output (again: even more)"
opts_end

section .bss
verbose: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    print "verbosity %d\n", qword [verbose]
    quit 0
```
```text
$ ./build/loud
verbosity 0
$ ./build/loud -vv --verbose -v
verbosity 4
```

## Notes
- Start from another value by putting it into `.data`.

## Under the hood
An entry of kind `NK_OPT_COUNT`: `inc qword [VAR]`.

## See also
- [[opt_flag]]
- [[opts.inc]]
