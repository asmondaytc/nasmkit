---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_flag

An option without a value that sets a variable: to 1, or to the `VALUE` given. Only inside a table.

## Syntax
```nasm
opt_flag S, L, VAR, HELP [, VALUE]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `VAR` | the qword it sets | a label |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |
| `VALUE` | what it stores (default 1) | a constant |

## Result
When the option is given, `qword [VAR]` = `VALUE`. `--name=x` is a mistake (`option --name takes no value`).

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
Several flags can set one variable to different values: the last one given wins. That is how a program picks one of several modes:
```nasm
; mode.asm - one variable, three flags
%include "args.inc"
%include "opts.inc"

MODE_LIST   equ 0
MODE_DELETE equ 1
MODE_LINK   equ 2

opts_begin options, "mode [options]"
  opt_flag 'q', "quiet",  quiet, "print less"
  opt_flag 'd', "delete", mode,  "delete the copies", MODE_DELETE
  opt_flag 'L', "link",   mode,  "replace the copies by hard links", MODE_LINK
opts_end

section .bss
quiet: resq 1
mode:  resq 1                   ; MODE_LIST if neither is given

section .text
global _start
_start:
    args_init
    opts_parse options
    print "quiet=%d mode=%d\n", qword [quiet], qword [mode]
    quit 0
```
```text
$ ./build/mode
quiet=0 mode=0
$ ./build/mode -qd
quiet=1 mode=1
$ ./build/mode --delete --link
quiet=0 mode=2
$ ./build/mode --quiet=yes
mode: option --quiet takes no value
usage: mode [options]   (mode -h: help)
```

## Notes
- Short flags can be written together: `-qd` is `-q -d`.
- Long names can be shortened as long as they stay unambiguous: `--del` is `--delete`.
- To turn something off that is on by default, give the default in `.data` and a flag with `VALUE` 0: `opt_flag 0, "no-color", color, "no colors", 0`.

## Under the hood
An entry of kind `NK_OPT_FLAG`; [[opts_parse]] stores the entry's `a` field (`VALUE`) into `VAR`.

## See also
- [[opt_count]], [[opt_choice]]
- [[opts.inc]]
