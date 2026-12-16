---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_get_bool

Look up a yes/no setting, with a default.

## Syntax
```nasm
ini_get_bool H, SEC, KEY, DEFAULT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle from [[ini_load]] or [[ini_parse]] | register, `qword [mem]` |
| `SEC` | section name | "literal", label, register |
| `KEY` | key name | "literal", label, register |
| `DEFAULT` | the value to use otherwise (normally 0 or 1) | immediate, register, `qword [mem]` |

## Result
- `rax` = 1 for `yes`, `true`, `on`, `1`; 0 for `no`, `false`, `off`, `0` (letters in any case); `DEFAULT` for a missing key or any other value.
- `rdx` = 1 if the answer came from the file, 0 if `rax` is `DEFAULT`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_get_bool.asm - switches
%include "ini.inc"
%include "fmt.inc"

section .rodata
text:   db "[log]", 10
        db "verbose = Yes", 10
        db "color = off", 10
        db "debug = maybe", 10
text_len equ $ - text

section .text
global _start
_start:
    ini_parse text, text_len
    or_die "parse"
    mov rbx, rax
    ini_get_bool rbx, "log", "verbose", 0
    print "verbose %d (from file %d)\n", rax, rdx
    ini_get_bool rbx, "log", "color", 1
    print "color   %d (from file %d)\n", rax, rdx
    ini_get_bool rbx, "log", "debug", 0
    print "debug   %d (from file %d)\n", rax, rdx
    ini_get_bool rbx, "log", "syslog", 1
    print "syslog  %d (from file %d)\n", rax, rdx
    ini_free rbx
    sys_exit 0
```
```text
$ ./build/ini_get_bool
verbose 1 (from file 1)
color   0 (from file 1)
debug   0 (from file 0)
syslog  1 (from file 0)
```

## Notes
- A value that is neither (`maybe`) gives the default with `rdx` = 0, the same as a missing key; use [[ini_get]] to tell them apart and report it.

## Under the hood
[[nk_ini_get_bool]] calls [[nk_ini_get]] and compares the value, lower-cased, with the eight words.

## See also
- [[ini_get]], [[ini_get_num]], [[ini.inc]]
