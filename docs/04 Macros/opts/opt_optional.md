---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_optional

Make the value of the option above it optional, GNU style: `--color` alone or `--color=WHEN`, `-c` alone or `-cWHEN`. Without a value the option gets `VALUE`, written in the table. Only inside a table, right after an option that takes a value.

## Syntax
```nasm
opt_optional VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | what the option gets when it is given without a value: a string read exactly as if it had been typed (`"always"` for [[opt_choice]], `"8"` for [[opt_number]], `"1m"` for [[opt_size]]); for [[opt_call]] also 0: the function is called with 0 | a string, or 0 after [[opt_call]] |

## Result
The option before it takes its value only when it is attached: `--color=never`, `-cnever` (and `-color=never` with `OPTS_LONG_ONLY`). Given alone (`--color`, `-c`, or last in a cluster: `-vc`) it is applied with `VALUE`. The next argument is never taken: `-c never` is `-c` alone and the operand `never`. The help shows the value in brackets: `-c, --color[=WHEN]`, `-c[WHEN]` for a short-only option.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; colors.asm - options whose value may be left out
%include "args.inc"
%include "opts.inc"

opts_begin options, "colors [options] [FILE...]"
  opt_choice 'c', "color", color, "never|always|auto", "colour the output (alone: always)"
  opt_optional "always"
  opt_number 'j', "jobs", jobs, "N", "run N jobs at once (alone: 8)", 1, 64
  opt_optional "8"
opts_end

section .data
color: dq 2                     ; not given: auto
jobs:  dq 1                     ; not given: 1

section .text
global _start
_start:
    args_init
    opts_parse options
    print "color=%d jobs=%d, %d files\n", qword [color], qword [jobs], rax
    quit 0
```
```text
$ ./build/colors
color=2 jobs=1, 0 files
$ ./build/colors --color
color=1 jobs=1, 0 files
$ ./build/colors --color=never a b
color=0 jobs=1, 2 files
$ ./build/colors -cnever
color=0 jobs=1, 0 files
$ ./build/colors -c never
color=1 jobs=1, 1 files
$ ./build/colors -j
color=2 jobs=8, 0 files
$ ./build/colors -j4
color=2 jobs=4, 0 files
$ ./build/colors --col=x
colors: option --col: 'x' is not one of: never, always, auto
usage: colors [options] [FILE...]   (colors -h: help)
$ ./build/colors -h
usage: colors [options] [FILE...]

Options:
  -c, --color[=never|always|auto]
                  colour the output (alone: always)
  -j, --jobs[=N]  run N jobs at once (alone: 8)
  -h, --help      show this help and exit
```

## Notes
- **Three values to tell apart:** the variable's starting value in `.data` (the option not given: `auto` above), `VALUE` (the option given alone: `always`), and a value typed with it (`--color=never`). Say the second in the help text (`(alone: always)`): the brackets show that the value may be left out, not what it then is.
- `VALUE` is checked like a typed value, but only when it is used: a misspelt `opt_optional "alway"` gives `option --color: 'alway' is not one of: ...` at run time. Test the option alone once.
- `--color=` (an empty value) is a value, the empty string, not the option alone.
- [[opt_string]] gets the address of `VALUE`; [[opt_list]] appends it; [[opt_call]] with `opt_optional 0` is called with 0 (`rdi` = 0), so the function can tell "alone" from any typed value.
- After an option without a value ([[opt_flag]], [[opt_count]], an [[opt_call]] with `META` 0), twice for one option, or outside a table: an assembly error, `opt_optional must follow an option that takes a value`. `opt_optional 0` after anything but [[opt_call]]: `opt_optional 0 is only for opt_call`.

## Under the hood
Sets the flag `NK_OPTF_OPTIONAL` in the entry's `flags` byte and puts the address of `VALUE` (or 0) in its `b` field. The entry is already written when `opt_optional` comes, so both are symbols the entry refers to; the next entry (or [[opts_end]]) defines them as 0 when no `opt_optional` came. When the option has no attached value, [[nk_opts_parse]] uses the `b` field instead of taking the next argument.

## See also
- [[opt_choice]], [[opt_number]], [[opt_string]], [[opt_call]]
- [[opts.inc]]
