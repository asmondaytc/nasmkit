---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_begin

Start a table of command-line options: the usage line, a description, then one `opt_*` line per option, closed by [[opts_end]]. [[opts_parse]] reads the arguments with it.

## Syntax
```nasm
opts_begin NAME, USAGE [, DESCRIPTION]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | label of the table, for [[opts_parse]] and [[opts_help]] | a new label |
| `USAGE` | the usage line without `usage: `; its first word is the program name in messages | a string |
| `DESCRIPTION` | text under the usage line in the help (optional) | a string; backquotes for `\n` |

## Result
A table in `.data` named `NAME`: a header (usage, description, mode, operand limits, exit status, and after [[opts_parse]] the operands), the options, a 0 at the end.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
A greeting with a name and a flag. The table can stand anywhere in the file: it puts itself into `.data`.
```nasm
; greet.asm - a greeting with two options
%include "args.inc"
%include "opts.inc"
%include "str.inc"

opts_begin options, "greet [options]", "Say hello to someone."
  opt_string 'n', "name",  name,  "NAME", "who to greet (default: world)"
  opt_flag   's', "shout", shout, "in capital letters"
opts_end

section .data
name:  dq world                 ; the default, if -n is not given
world: db "world", 0

section .bss
shout: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    .if qword [shout] != 0
        str_upper qword [name]
    .endif
    print "Hello, %s!\n", qword [name]
    quit 0
```
```text
$ ./build/greet
Hello, world!
$ ./build/greet -s --name=Ada
Hello, ADA!
$ ./build/greet -sn Bob
Hello, BOB!
$ ./build/greet --help
usage: greet [options]
Say hello to someone.

Options:
  -n, --name=NAME  who to greet (default: world)
  -s, --shout      in capital letters
  -h, --help       show this help and exit
$ ./build/greet -x; echo "exit status $?"
greet: unknown option -x
usage: greet [options]   (greet -h: help)
exit status 2
```

## Notes
- Between `opts_begin` and [[opts_end]] go the settings [[opts_mode]], [[opts_operands]], [[opts_version]], [[opts_epilog]], [[opts_status]] and the options [[opt_flag]], [[opt_count]], [[opt_number]], [[opt_size]], [[opt_string]], [[opt_list]], [[opt_choice]], [[opt_call]] (each may be followed by [[opt_optional]]) and the subcommands [[opts_command]], in any order. The options appear in the help in the order of the table.
- `-h` and `--help` come by themselves (unless the table uses those names for something else); so does `--version` with [[opts_version]].
- Variables keep their value when an option is not given: put the default into `.data` (as `name` above), zero is the default in `.bss`.
- Do not name your variables like the macros (`opt_count`, `opt_list` ...): NASM would warn that the macro needs parameters. `opt_verbose`, `opt_files` are fine.
- The table is ordinary data, so a program can have several (one per subcommand, say) and pass the one it needs to [[opts_parse]].

## Under the hood
Uses NASM's context stack (`%push nk_opts`), so the settings and options know which table they belong to and an `opt_*` line outside a table is an assembly error. Strings go to `.rodata` with `[section .rodata]` ... `__SECT__`, the table to `.data`. The header fields that later lines set ([[opts_mode]] ...) are symbols that [[opts_end]] defines. The layout is the `NkOpts` and `NkOpt` structures in `include/opts.inc`.

## See also
- [[opts_end]], [[opts_parse]]
- [[Recipe - Command-Line Options]]
- [[opts.inc]]
