---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_get_num

Look up a value as a whole number, with a default for a missing or unusable value.

## Syntax
```nasm
ini_get_num H, SEC, KEY, DEFAULT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle from [[ini_load]] or [[ini_parse]] | register, `qword [mem]` |
| `SEC` | section name (`""` or 0: before the first section) | "literal", label, register |
| `KEY` | key name | "literal", label, register |
| `DEFAULT` | the value to use otherwise | immediate, register, `qword [mem]` |

## Result
- `rax` = the number, or `DEFAULT`.
- `rdx` = 1 if the number came from the file, 0 if `rax` is `DEFAULT`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_get_num.asm - numbers, and what falls back to the default
%include "ini.inc"
%include "fmt.inc"

section .rodata
text:   db "port = 8080", 10
        db "offset = -12", 10
        db "mask = 0xFF00", 10
        db "big = 99999999999999999999", 10
        db "timeout = 30s", 10
text_len equ $ - text
keys:   dq w1, w2, w3, w4, w5, w6
w1:     db "port", 0
w2:     db "offset", 0
w3:     db "mask", 0
w4:     db "big", 0
w5:     db "timeout", 0
w6:     db "missing", 0

section .text
global _start
_start:
    ini_parse text, text_len
    or_die "parse"
    mov rbx, rax
    xor r12d, r12d
.each:
    mov r13, [keys + r12*8]
    ini_get_num rbx, "", r13, -1
    print "%-8s %6d  from file: %d\n", r13, rax, rdx
    inc r12
    cmp r12, 6
    jb .each
    ini_free rbx
    sys_exit 0
```
```text
$ ./build/ini_get_num
port       8080  from file: 1
offset      -12  from file: 1
mask      65280  from file: 1
big          -1  from file: 0
timeout      -1  from file: 0
missing      -1  from file: 0
```

## Notes
- Accepted: an optional `+` or `-`, then decimal digits, or `0x` and up to 16 hex digits (either case). Nothing else may follow: `30s` is not a number.
- A decimal number must fit in a signed 64-bit value; a hex one is taken as a 64-bit pattern (`0xFFFFFFFFFFFFFFFF` is -1).
- Range checks (a port from 1 to 65535) are up to the program: `rdx` tells whether the user wrote the value.

## Under the hood
[[nk_ini_get_num]] calls [[nk_ini_get]] and converts the string, checking for overflow.

## See also
- [[ini_get]], [[ini_get_bool]], [[ini.inc]]
