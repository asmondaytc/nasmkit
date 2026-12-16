---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_choice

An option whose value must be one of a few words (`--sort=name|size|time`); the variable gets the word's number. Only inside a table.

## Syntax
```nasm
opt_choice S, L, VAR, "word|word|...", HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `VAR` | the qword that gets the index: 0 for the first word, 1 for the second ... | a label |
| `"a\|b\|c"` | the words, separated by `\|`; the help shows them as the value's name | a string |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |

## Result
`qword [VAR]` = the index of the word given. Another word: `option -k: 'x' is not one of: oldest, newest, shortest, first`, the usage line, exit 2.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
The index is easy to turn into anything else with a table of your own, as [[Application - ff]] does for `-type`:
```nasm
; sort.asm - one of three words
%include "args.inc"
%include "opts.inc"

opts_begin options, "sort [options]"
  opt_choice 's', "sort", order, "name|size|time", "sort by"
opts_end

section .data
order: dq 0                     ; name, if not given
names: dq by_name, by_size, by_time
by_name: db "by name", 0
by_size: db "biggest first", 0
by_time: db "newest first", 0

section .text
global _start
_start:
    args_init
    opts_parse options
    mov rax, [order]
    print "sorting %s\n", qword [names + rax*8]
    quit 0
```
```text
$ ./build/sort
sorting by name
$ ./build/sort --sort=time
sorting newest first
$ ./build/sort -s size
sorting biggest first
$ ./build/sort -s date
sort: option -s: 'date' is not one of: name, size, time
usage: sort [options]   (sort -h: help)
$ ./build/sort -h
usage: sort [options]

Options:
  -s, --sort=name|size|time  sort by
  -h, --help                 show this help and exit
```

## Notes
- The words must be given in full and with the same case (`--sort=t` is refused); the option's own name can still be shortened (`--so=time`).

## Under the hood
An entry of kind `NK_OPT_CHOICE`, the words in its `b` field; the value is compared with each word between the `|`s.

## See also
- [[opt_flag]] (with `VALUE`: another way to choose a mode)
- [[opts.inc]]
