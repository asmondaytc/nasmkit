---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opts_mode

Where options may stand among the other arguments, and whether long options take one dash. Only inside a table.

## Syntax
```nasm
opts_mode MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MODE` | `OPTS_PERMUTE` (the default), `OPTS_IN_ORDER` or `OPTS_OPERANDS_FIRST`, plus `OPTS_LONG_ONLY` if wanted | a constant expression |

## Result
Sets the table's mode:

| Mode | Options are read | Like |
|---|---|---|
| `OPTS_PERMUTE` | anywhere: `prog a -v b` is `prog -v a b` | GNU tools (`grep`, `ls`) |
| `OPTS_IN_ORDER` | until the first operand; everything after it is an operand | POSIX; `env`, `nice`, `xargs`, programs that run a command |
| `OPTS_OPERANDS_FIRST` | after the operands; an operand after an option is a mistake | `find DIR... -name ...` |
| `+ OPTS_LONG_ONLY` | long options with one dash (`-name`) too | `find`, `gcc -static` |

`--` always ends the options: what follows are operands.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
A program that runs a command with options of its own must stop at the command's name, or it would take the command's options as its own:
```nasm
; each.asm - print the command it would run (options end at the command)
%include "args.inc"
%include "opts.inc"

opts_begin options, "each [-n] COMMAND [ARG...]", "Show a command, word by word."
  opts_mode OPTS_IN_ORDER
  opts_operands 1, -1
  opt_flag 'n', "number", number, "number the words"
opts_end

section .bss
number: resq 1

section .text
global _start
_start:
    args_init
    opts_parse options
    mov r12, rax                ; how many
    mov r13, rdx                ; the words
    xor ebx, ebx
    .while rbx u< r12
        .if qword [number] != 0
            print "%d: ", rbx
        .endif
        print "%s\n", qword [r13 + rbx*8]
        inc rbx
    .endw
    quit 0
```
```text
$ ./build/each -n ls -l -a
0: ls
1: -l
2: -a
$ ./build/each ls -n
ls
-n
```

## Notes
- With `OPTS_LONG_ONLY`, `-name` is the long option `name`; `-x` alone is still the short option `x` if there is one; a word that is no long option is read as short letters if its first letter is one (`-vn` = `-v -n`). The help then shows `-name GLOB`, and messages say `-name`. That is how [[Application - ff]] reads `find`-style options.
- `OPTS_PERMUTE` is what users of GNU tools expect; take `OPTS_IN_ORDER` when operands may look like options and belong to someone else (a command and its arguments).

## Under the hood
The mode is a qword in the table's header (`NkOpts.mode`); [[opts_parse]] tests bit 2 for `OPTS_LONG_ONLY` and the low two bits for the order.

## See also
- [[opts_begin]], [[opts_operands]], [[opts_parse]]
- [[opts.inc]]
