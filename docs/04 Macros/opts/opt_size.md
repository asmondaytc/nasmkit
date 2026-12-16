---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_size

An option with a size in bytes as its value, with a unit if wanted: `4096`, `4096c`, `10k`, `2M`, `1G`, `1T`. Only inside a table.

## Syntax
```nasm
opt_size S, L, VAR, META, HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `VAR` | the qword that gets the number of bytes | a label |
| `META` | the value's name in the help (`-j, --jobs=N`) | a string |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |

## Result
`qword [VAR]` = the size in bytes. `k` or `K` multiplies by 1024, `M` or `m` by 1024², `G` or `g` by 1024³, `T` or `t` by 1024⁴; `c` (or nothing) means bytes. Anything else: `option -m: '5q' is not a size (like 4096, 10k, 2M, 1G)`, the usage line, exit 2.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
```nasm
; minsize.asm - a size with a unit
%include "args.inc"
%include "opts.inc"

opts_begin options, "minsize [options]"
  opt_size 'm', "min-size", min_size, "SIZE", "skip files smaller than SIZE (k, M, G)"
opts_end

section .bss
min_size: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    print "%u bytes\n", qword [min_size]
    quit 0
```
```text
$ ./build/minsize -m 512
512 bytes
$ ./build/minsize --min-size=10k
10240 bytes
$ ./build/minsize -m2M
2097152 bytes
$ ./build/minsize -m 2m
2097152 bytes
$ ./build/minsize -m 1.5G
minsize: option -m: '1.5G' is not a size (like 4096, 10k, 2M, 1G)
usage: minsize [options]   (minsize -h: help)
```

## Notes
- Units are powers of 1024, as in `find`, `du` and `ls -lh`, in either case (`2M` = `2m`; only `c` is bytes, never a unit). No fractions: write `1536M`, not `1.5G`.
- A size that would not fit in 64 bits is refused.

## Under the hood
An entry of kind `NK_OPT_SIZE`: the digits with an overflow check, then one optional unit letter (`c`, `k`, `m`, `g`, `t` in either case), then the end of the value; a shift by 10, 20, 30 or 40 bits after checking that the number fits.

## See also
- [[opt_number]]
- [[opts.inc]]
