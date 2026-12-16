---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_list

An option that may be given several times, each value added to an array (`-g '*.c' -g '*.h'`). Only inside a table.

## Syntax
```nasm
opt_list S, L, COUNT, ARRAY, MAX, META, HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `COUNT` | the qword that counts the values | a label |
| `ARRAY` | room for `MAX` qwords: the addresses of the values | a label |
| `MAX` | how many values at most | a constant |
| `META` | the value's name in the help (`-j, --jobs=N`) | a string |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |

## Result
`qword [ARRAY + 8*i]` = address of the i-th value, `qword [COUNT]` = how many. One too many: `option -g given more than 16 times`, the usage line, exit 2.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; incl.asm - collect up to 4 folders
%include "args.inc"
%include "opts.inc"

MAXDIRS equ 4

opts_begin options, "incl [options]"
  opt_list 'I', "include", ndirs, dirs, MAXDIRS, "DIR", "also look in DIR (up to 4 times)"
opts_end

section .bss
ndirs: resq 1
dirs:  resq MAXDIRS

section .text
global _start
_start:
    args_init
    opts_parse options
    xor ebx, ebx
    .while rbx u< qword [ndirs]
        print "folder %d: %s\n", rbx, qword [dirs + rbx*8]
        inc rbx
    .endw
    quit 0
```
```text
$ ./build/incl -I lib --include=src -Iinclude
folder 0: lib
folder 1: src
folder 2: include
$ ./build/incl -I1 -I2 -I3 -I4 -I5
incl: option -I given more than 4 times
usage: incl [options]   (incl -h: help)
```

## Notes
- `COUNT` is not reset by [[opts_parse]]; start it at 0 (`.bss`).

## Under the hood
An entry of kind `NK_OPT_LIST`, with `ARRAY` in its `a` field and `MAX` in `c`: `mov [ARRAY + COUNT*8], value` and `inc qword [COUNT]`, after checking `COUNT < MAX`.

## See also
- [[opt_string]]
- [[Application - seek]]: `-g GLOB`, up to 16 times
- [[opts.inc]]
