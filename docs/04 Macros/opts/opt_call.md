---
tags: [macro, layer/opts]
layer: "[[opts.inc]]"
---
# opt_call

An option handled by a function of your own: it checks and stores the value and returns 0, or the reason the value is wrong. For anything the other kinds do not cover. Only inside a table.

## Syntax
```nasm
opt_call S, L, FUNC, META, HELP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | short name: `-S`; 0 for none | a character in quotes (`'v'`), or 0 |
| `L` | long name: `--L`; 0 for none | a string (`"verbose"`), or 0 |
| `FUNC` | `FUNC(value)` (C calling convention: `rdi`; a `proc` works), returns `rax` = 0 or the address of a NUL-terminated reason | a label |
| `META` | the value's name in the help; 0: the option takes no value and `FUNC` gets 0 | a string or 0 |
| `HELP` | the line in the help; `\n` in a backquoted string starts another line | a string |

## Result
`FUNC` runs each time the option is given, while the arguments are read (in their order). A reason comes out as `PROGRAM: option -s: REASON`, with the usage line, exit 2.

## Registers
- **Clobbers:** nothing: it only puts data into the program (the table in `.data`, its strings in `.rodata`) and comes back to the section you were in
- **Preserves:** every register

## Example
A size `WIDTHxHEIGHT`, read with [[parse_udec]]; [[sprint]] puts the value into the reason:
```nasm
; geom.asm - an option with a value checked by a function
%include "args.inc"
%include "opts.inc"

opts_begin options, "geom [options]"
  opt_call 'g', "geometry", set_geometry, "WxH", "window size, e.g. 640x480"
opts_end

section .data
width:  dq 80
height: dq 25

section .bss
reason: resb 100

section .text
global _start

; set_geometry(text) -> rax = 0, or why the text is no size
proc set_geometry, text
    uses rbx
    parse_udec qword [text]
    .if rdx == [text] || byte [rdx] != 'x'
        jmp .bad
    .endif
    mov rbx, rax
    lea rcx, [rdx + 1]
    parse_udec rcx
    .if byte [rdx] != 0 || rax == 0 || rbx == 0
        jmp .bad
    .endif
    mov [width], rbx
    mov [height], rax
    return 0
.bad:
    sprint reason, 100, "'%s' is not WIDTHxHEIGHT", qword [text]
    return reason
endproc

_start:
    args_init
    opts_parse options
    print "%d x %d\n", qword [width], qword [height]
    quit 0
```
```text
$ ./build/geom -g 640x480
640 x 480
$ ./build/geom --geometry=big
geom: option --geometry: 'big' is not WIDTHxHEIGHT
usage: geom [options]   (geom -h: help)
```

## Notes
- `FUNC` is called with the stack aligned to 16 bytes, so it may call C functions.
- With `META` 0 (no value) it is an action: count something, set two variables at once, print a list and [[quit]].

## Under the hood
Kinds `NK_OPT_CALL` and `NK_OPT_CALL0`, the function in the entry's `a` field, called with [[ccall_raw]] (not [[ccall]], which would clear `rax` first).

## See also
- [[opt_number]], [[opt_string]]
- [[Application - ff]]: `-size [+|-]N` is an `opt_call`
- [[opts.inc]]
