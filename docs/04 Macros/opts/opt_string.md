---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_string

An option with any text as its value (`-o FILE`). The variable gets a pointer to it; the last one given wins. Only inside a table.

## Syntax
```nasm
opt_string S, L, VAR, META, HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `VAR` | the qword that gets the address of the value (a NUL-terminated string) | a label |
| `META` | the value's name in the help (`-j, --jobs=N`) | a string |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |

## Result
`qword [VAR]` = address of the value: it points into the program's arguments and stays valid for the whole run. An empty value (`-o ''`, `--output=`) is allowed.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; out.asm - a file name option with a default
%include "args.inc"
%include "opts.inc"

opts_begin options, "out [options]"
  opt_string 'o', "output", output, "FILE", "write to FILE (default: out.txt)"
opts_end

section .data
output:  dq def_out
def_out: db "out.txt", 0

section .text
global _start
_start:
    args_init
    opts_parse options
    print "writing to %s\n", qword [output]
    quit 0
```
```text
$ ./build/out
writing to out.txt
$ ./build/out -o a.txt --output b.txt
writing to b.txt
$ ./build/out -o
out: option -o needs a value
usage: out [options]   (out -h: help)
```

## Notes
- For an option that may be given several times, use [[opt_list]]; for one of a few fixed words, [[opt_choice]].

## Under the hood
An entry of kind `NK_OPT_STRING`: the value's address is stored as it is, nothing is copied.

## See also
- [[opt_list]], [[opt_choice]], [[opt_call]]
- [[opts.inc]]
