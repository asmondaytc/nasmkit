---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_command

A subcommand, as in `git commit -m X` or `nk run`: the first operand picks it, and the arguments after it are read with a table of its own (its own options, operands, `-h` and messages). Only inside a table.

## Syntax
```nasm
opts_command NAME, TABLE, HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the command as typed (`"run"`); not empty, not starting with `-`, each name once per table | a string |
| `TABLE` | the table for the arguments after it, made with [[opts_begin]] ... [[opts_end]] (before or after this table in the file; two commands may share one) | a label |
| `HELP` | the line after the name in the help's `Commands:` list; `\n` in a backquoted string starts another line | a string |

## Result
A table with commands reads options until its first operand, which must be one of its commands (`unknown command 'x'`, or `missing command` if there is none); from the next argument on, [[opts_parse]] goes on with the command's table. Afterwards `rax`/`rdx` are the operands of the command's table, `rcx` is that table, and `qword [T + NkOpts.command]` in each table `T` with commands holds the number of the command chosen there (0 for its first `opts_command`). `-h` on the top table lists the options and then the commands; `PROGRAM COMMAND -h` shows the command's own help.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; todo.asm - commands, each with its own options
%include "args.inc"
%include "opts.inc"

opts_begin options, "todo [options] COMMAND [ARGS...]", "Keep a list of things to do."
  opts_epilog "todo COMMAND -h: the options of COMMAND."
  opt_flag 'q', "quiet", quiet, "say nothing when it works"
  opts_command "add",  add_opts,  "add TEXT to the list"
  opts_command "list", list_opts, "show the list"
opts_end

opts_begin add_opts, "todo add [options] TEXT", "Add TEXT to the list."
  opts_operands 1, 1
  opt_number 'p', "priority", prio, "N", "-10 (low) to 10 (high), default 0", -10, 10
opts_end

opts_begin list_opts, "todo list [options]", "Show the list."
  opts_operands 0, 0
  opt_flag 'a', "all", all, "also the things that are done"
opts_end

section .bss
quiet: resq 1
prio:  resq 1
all:   resq 1

section .text
global _start
_start:
    args_init
    opts_parse options              ; rcx = the command's table
    .if rcx == add_opts
        print "add '%s', priority %d, quiet %d\n", qword [rdx], qword [prio], qword [quiet]
    .else
        print "list, all %d, quiet %d\n", qword [all], qword [quiet]
    .endif
    quit 0
```
```text
$ ./build/todo -h
usage: todo [options] COMMAND [ARGS...]
Keep a list of things to do.

Options:
  -q, --quiet  say nothing when it works
  -h, --help   show this help and exit

Commands:
  add   add TEXT to the list
  list  show the list

todo COMMAND -h: the options of COMMAND.
$ ./build/todo add -h
usage: todo add [options] TEXT
Add TEXT to the list.

Options:
  -p, --priority=N  -10 (low) to 10 (high), default 0
  -h, --help        show this help and exit
$ ./build/todo -q add -p -3 'buy milk'
add 'buy milk', priority -3, quiet 1
$ ./build/todo list --all
list, all 1, quiet 0
$ ./build/todo
todo: missing command
usage: todo [options] COMMAND [ARGS...]   (todo -h: help)
$ ./build/todo frob
todo: unknown command 'frob'
usage: todo [options] COMMAND [ARGS...]   (todo -h: help)
$ ./build/todo add
todo: missing operand
usage: todo add [options] TEXT   (todo add -h: help)
$ ./build/todo list -q
todo: unknown option -q
usage: todo list [options]   (todo list -h: help)
```

## Notes
- **Global options come before the command** (`todo -q add ...`), the command's options after it, as with `git`: `todo list -q` is an unknown option of `list`. To accept an option in both places, put it in both tables with the same variable.
- Names are matched exactly (no shortening, unlike long options). `--` before the command ends the global options; the command's arguments are then read normally.
- The command's table has the usual settings: [[opts_operands]], [[opts_mode]] (any order), [[opts_epilog]]. `--version` ([[opts_version]]) belongs to the table that declares it, usually the top one.
- Messages after the command show the command's usage line and the hint `(todo add -h: help)`; [[opts_fail]] after [[opts_parse]] does the same.
- **Nesting:** a command's table may have commands of its own (`prog remote add NAME URL`); the hint then names all of them (`prog remote add -h`).
- A table with commands has no operands of its own: [[opts_operands]] in it, or `OPTS_OPERANDS_FIRST`, is an assembly error. A name twice: `command "add" is in the table twice`.
- In the help, the commands come after the options, in a column of their own, in the order of the table.

## Under the hood
An entry of kind `NK_OPT_COMMAND` with the name in its `long` field and the table in its `var` field; option lookups skip it. [[nk_opts_parse]] keeps one loop over the arguments and switches its table when an operand names a command, keeping the names (up to 8 levels) for the hint.

## See also
- [[opts_parse]], [[opts_begin]], [[opts_help]]
- [[Recipe - Command-Line Options]]
- [[opts.inc]]
