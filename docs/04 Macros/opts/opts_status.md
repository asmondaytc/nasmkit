---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_status

The exit status for a usage mistake (unknown option, bad value, wrong number of operands, [[opts_fail]]). The default is 2, as GNU tools use; `find` uses 1. Only inside a table.

## Syntax
```nasm
opts_status N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `N` | the exit status | a number |

## Result
Sets the header's `status`.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; st.asm - mistakes exit with status 1
%include "args.inc"
%include "opts.inc"

opts_begin options, "st [options]"
  opts_status 1
  opt_number 'n', "count", count, "N", "how many"
opts_end

section .bss
count: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    quit 0
```
```text
$ ./build/st -n many; echo "exit status $?"
st: option -n: 'many' is not a number
usage: st [options]   (st -h: help)
exit status 1
```

## Notes
- `-h` and `--version` always exit with 0.

## Under the hood
[[opts_parse]] and [[opts_fail]] end the program with `nk_exit(status)` ([[quit]]), so an exit hook (the terminal of a full-screen program) still runs.

## See also
- [[opts_fail]], [[opts_begin]]
- [[opts.inc]]
