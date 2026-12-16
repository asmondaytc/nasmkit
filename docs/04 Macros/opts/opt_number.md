---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_number

An option with a whole number as its value (`-j 4`, `--jobs=4`), optionally within limits. Only inside a table.

## Syntax
```nasm
opt_number S, L, VAR, META, HELP [, MIN, MAX]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `VAR` | the qword that gets the number | a label |
| `META` | the value's name in the help (`-j, --jobs=N`) | a string |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |
| `MIN`, `MAX` | the allowed range, unsigned (default 0 to 2⁶⁴-1) | constants |

## Result
`qword [VAR]` = the number. A value that is not only decimal digits (or does not fit in 64 bits): `option -j: 'x' is not a number`; outside the range: `option -j: '0' is out of range (1 to 64)`; each with the usage line and exit 2.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; jobs.asm - a number between 1 and 64
%include "args.inc"
%include "opts.inc"

opts_begin options, "jobs [options]"
  opt_number 'j', "jobs", jobs, "N", "run N jobs at once (1 to 64)", 1, 64
opts_end

section .data
jobs: dq 4                      ; the default

section .text
global _start
_start:
    args_init
    opts_parse options
    print "%d jobs\n", qword [jobs]
    quit 0
```
```text
$ ./build/jobs
4 jobs
$ ./build/jobs -j8
8 jobs
$ ./build/jobs --jobs 12
12 jobs
$ ./build/jobs -j 0
jobs: option -j: '0' is out of range (1 to 64)
usage: jobs [options]   (jobs -h: help)
$ ./build/jobs --jobs=lots
jobs: option --jobs: 'lots' is not a number
usage: jobs [options]   (jobs -h: help)
```

## Notes
- The value can be attached (`-j8`, `--jobs=8`) or be the next argument (`-j 8`, `--jobs 8`); the next argument is taken even when it starts with `-`.
- No sign, no spaces, no `0x`: for anything else use [[opt_call]] with your own check, or [[opt_string]] and check after [[opts_parse]].

## Under the hood
An entry of kind `NK_OPT_NUMBER`; the digits are read with an overflow check (`mul` and `add` with the carry flag), then compared with the entry's `a` (`MIN`) and `c` (`MAX`) fields, unsigned.

## See also
- [[opt_size]], [[opt_string]], [[opt_call]]
- [[opts.inc]]
