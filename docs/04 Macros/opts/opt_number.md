---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_number

An option with a whole number as its value (`-j 4`, `--jobs=4`), optionally within limits; negative numbers too (`-o -5`) when the lower limit is below 0. Only inside a table.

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
| `MIN`, `MAX` | the allowed range (default 0 to 2⁶⁴-1, unsigned). A negative `MIN` makes the option signed: `-5` and `+5` are accepted and the range is compared signed; `OPTS_INT_MIN`, `OPTS_INT_MAX` (-2⁶³, 2⁶³-1) for no limit on a side | constants |

## Result
`qword [VAR]` = the number. A value that is not only decimal digits (signed: after one `-` or `+`), or does not fit in 64 bits (signed: -2⁶³ to 2⁶³-1): `option -j: 'x' is not a number`; outside the range: `option -j: '0' is out of range (1 to 64)`, signed `(-10 to 10)`, `(at least -20)` when `MAX` is `OPTS_INT_MAX`, `(at most 10)` when `MIN` is `OPTS_INT_MIN`; each with the usage line and exit 2.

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

Negative numbers: a range below 0 makes the option signed.

```nasm
; offset.asm - negative numbers
%include "args.inc"
%include "opts.inc"

opts_begin options, "offset [options]"
  opt_number 'o', "offset", offset, "N", "move by N lines (-1000 to 1000)", -1000, 1000
  opt_number 't', "tz", tz, "MIN", "UTC offset in minutes (any number)", OPTS_INT_MIN, OPTS_INT_MAX
opts_end

section .bss
offset: resq 1
tz:     resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    print "offset %d, tz %d\n", qword [offset], qword [tz]
    quit 0
```
```text
$ ./build/offset -o -5
offset -5, tz 0
$ ./build/offset --offset=-20 -t+60
offset -20, tz 60
$ ./build/offset -o-1001
offset: option -o: '-1001' is out of range (-1000 to 1000)
usage: offset [options]   (offset -h: help)
$ ./build/offset -t -9223372036854775808
offset 0, tz -9223372036854775808
$ ./build/offset -5
offset: unknown option -5
usage: offset [options]   (offset -h: help)
```

## Notes
- The value can be attached (`-j8`, `--jobs=8`) or be the next argument (`-j 8`, `--jobs 8`); the next argument is taken even when it starts with `-`, so `-o -5` is the number -5.
- **`-5` on its own is an option**, as with GNU `getopt`: a cluster of the short option `5` (`unknown option -5`, unless the table has a digit option such as `opt_flag '1'`), never a number or an operand. A negative number as an operand goes after `--`: `prog -- -5`.
- No spaces, no `0x`, no sign unless `MIN` is negative: for anything else use [[opt_call]] with your own check, or [[opt_string]] and check after [[opts_parse]].
- A signed range is chosen by the sign of `MIN` alone, so an unsigned `MIN` of 2⁶³ or more would be read as negative: use a signed range or [[opt_call]] for those.
- With [[opt_optional]] after it, the value may be left out (`-j` alone: the table's value).

## Under the hood
An entry of kind `NK_OPT_NUMBER`; the digits are read with an overflow check (`mul` and `add` with the carry flag), then compared with the entry's `a` (`MIN`) and `c` (`MAX`) fields, unsigned; with the entry flag `NK_OPTF_SIGNED` (set when `MIN` < 0) a sign is read first and the compares are signed.

## See also
- [[opt_size]], [[opt_string]], [[opt_call]], [[opt_optional]]
- [[opts.inc]]
