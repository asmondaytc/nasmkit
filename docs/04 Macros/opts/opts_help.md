---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_help

Print a table's help text to standard output, as `-h` would, and return.

## Syntax
```nasm
opts_help NAME
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the table ([[opts_begin]]) | label, register, `qword [mem]` |

## Result
The help on stdout: `usage: ` and the usage line, the description, `Options:` with one aligned line per option (`-h, --help` and `--version` included; an optional value in brackets: `--color[=WHEN]`), `Commands:` with one line per [[opts_command]] if the table has commands, the epilog.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11 (like other library calls)
- **Preserves:** rbx, rbp, r12–r15

## Example
Some programs show their help when they are started without arguments:
```nasm
; bare.asm - help when there is nothing to do
%include "args.inc"
%include "opts.inc"

opts_begin options, "bare [options] FILE...", "Do something with each FILE."
  opt_flag   'f', "force", force, "do it even if it is a bad idea"
  opt_string 'o', "output", output, "FILE", "write the results to FILE"
  opt_count  'v', "verbose", verbose, "tell more"
  opt_flag    0,  "dry-run", dry, "only say what would be done"
opts_end

section .bss
force:   resq 1
output:  resq 1
verbose: resq 1
dry:     resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    .if rax == 0
        opts_help options
        quit 0
    .endif
    print "%d files\n", rax
    quit 0
```
```text
$ ./build/bare
usage: bare [options] FILE...
Do something with each FILE.

Options:
  -f, --force        do it even if it is a bad idea
  -o, --output=FILE  write the results to FILE
  -v, --verbose      tell more
      --dry-run      only say what would be done
  -h, --help         show this help and exit
```

## Notes
- The left column is as wide as the widest option that fits in 30 columns, plus two spaces; a wider one gets its help on the next line. A `\n` in a help text continues it on another line, indented to the column.
- Values are shown as `--output=FILE` (with a short name too: `-o, --output=FILE`), long options without a short name are indented so the long names line up.

## Under the hood
[[nk_opts_help]] measures each option's left column by printing it in a counting-only mode, then prints for real; the output goes through a 4 KiB buffer.

## See also
- [[opts_epilog]], [[opts_begin]]
- [[opts.inc]]
