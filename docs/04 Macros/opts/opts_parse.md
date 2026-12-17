---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_parse

Read the program's arguments with a table: set the option variables, collect the operands, and deal with `-h`, `--version` and mistakes by itself.

## Syntax
```nasm
opts_parse NAME
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the table ([[opts_begin]]) | label, register, `qword [mem]` |

## Result
- `rax` = number of operands, `rdx` = address of their array: qwords pointing at the strings, with a 0 after the last one. They stay valid for the whole run; [[opts_operand]] gets one by number.
- `rcx` = the table that read the last arguments: with [[opts_command]], the chosen command's table (compare it: `.if rcx == add_opts`); without commands, `NAME` itself. `qword [T + NkOpts.command]` = the number of the command chosen in table `T` (0 for its first [[opts_command]]; -1 if none).
- `-h`/`--help`: the help on stdout, exit 0. `--version`: the version, exit 0.
- A mistake: one line `PROGRAM: what is wrong` and the usage line on stderr, exit 2 (or [[opts_status]]).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11 (like other library calls)
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; lines.asm - options mixed with operands
%include "args.inc"
%include "opts.inc"

opts_begin options, "lines [options] FILE...", "Pretend to count the lines of each FILE."
  opts_operands 1, -1
  opt_flag   'q', "quiet", quiet, "only the total"
  opt_number 'w', "width", width, "N", "numbers N columns wide"
opts_end

section .bss
quiet: resq 1
width: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    mov r12, rax                ; operands
    mov r13, rdx
    print "quiet=%d width=%d, %d files:", qword [quiet], qword [width], r12
    .while qword [r13] != 0
        print " %s", qword [r13]
        add r13, 8
    .endw
    print "\n"
    quit 0
```
```text
$ ./build/lines a.txt -q b.txt --width 6
quiet=1 width=6, 2 files: a.txt b.txt
$ ./build/lines -qw6 -- -odd-name.txt
quiet=1 width=6, 1 files: -odd-name.txt
$ ./build/lines -w
lines: option -w needs a value
usage: lines [options] FILE...   (lines -h: help)
$ ./build/lines --wid=x a
lines: option --wid: 'x' is not a number
usage: lines [options] FILE...   (lines -h: help)
$ ./build/lines -q
lines: missing operand
usage: lines [options] FILE...   (lines -h: help)
```

## Notes
- Call it once, after [[args_init]], before the program does anything else.
- **Forms:** short options together (`-qw6` = `-q -w 6`), values attached or as the next argument (`-w6`, `-w 6`, `--width=6`, `--width 6`), long names shortened while unambiguous (`--wid`), `--` ends the options, `-` alone is an operand (often standard input).
- **Commands** ([[opts_command]]): options before the command are read with `NAME`, the first operand is the command, the arguments after it are read with the command's table (its own operands, `-h`, messages; the hint says `PROGRAM COMMAND -h`).
- **Messages**, as GNU tools word them: `unknown option -k`, `unknown option --foo`, `option --ver is ambiguous: --verbose --version`, `option -w needs a value`, `option --quiet takes no value`, `option -w: 'x' is not a number`, `option -j: '0' is out of range (1 to 64)`, `missing operand`, `extra operand 'c'`, `'c' must come before the options` (with `OPTS_OPERANDS_FIRST`), `missing command`, `unknown command 'x'`, each followed by `usage: ... (PROGRAM -h: help)`.
- Not thread-safe (one table, one parse), and nothing to free: the operand array is one `mmap`ed block for the whole run.

## Under the hood
[[nk_opts_parse]] counts the table's entries and adds the automatic `-h`/`--help` and `--version` entries, maps an array with room for every argument, then reads `nk_argv` from 1: operands go into the array, options are looked up (short: by letter; long: an exact name, else the one name it starts) and applied by kind. In a table with commands the first operand is looked up among them (exact names only) and the loop goes on with the command's table, from the next argument. Messages are built in a 4 KiB buffer and written with one `write`, then [[quit]].

## See also
- [[opts_begin]], [[opts_operand]], [[opts_fail]], [[opts_command]]
- [[Recipe - Command-Line Options]]
- [[opts.inc]]
