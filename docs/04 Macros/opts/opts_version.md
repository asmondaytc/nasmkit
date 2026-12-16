---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_version

Give the program a `--version` option that prints `TEXT` and exits with status 0. Only inside a table.

## Syntax
```nasm
opts_version TEXT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TEXT` | what `--version` prints (a newline is added if it has none) | a string |

## Result
`--version` appears in the help (after `-h, --help`) and works.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; ver.asm - --version
%include "args.inc"
%include "opts.inc"

opts_begin options, "ver [options]"
  opts_version `ver 1.2.0\nNo warranty: it is an example.`
opts_end

section .text
global _start
_start:
    args_init
    opts_parse options
    print "running\n"
    quit 0
```
```text
$ ./build/ver --version
ver 1.2.0
No warranty: it is an example.
$ ./build/ver --vers
ver 1.2.0
No warranty: it is an example.
$ ./build/ver -h
usage: ver [options]

Options:
  -h, --help     show this help and exit
      --version  show the version and exit
```

## Notes
- Without `opts_version` there is no `--version`. If the table has its own option named `version`, that one counts and the automatic one is left out.
- No short name: `-V` and `-v` mean different things in different programs. Add `opt_call 'V', ...` yourself if you want one.

## Under the hood
Stored as a pointer in the header (`NkOpts.version`); [[opts_parse]] adds an automatic entry of kind `NK_OPT_VERSION` after the table's own entries.

## See also
- [[opts_epilog]], [[opts_begin]]
- [[opts.inc]]
