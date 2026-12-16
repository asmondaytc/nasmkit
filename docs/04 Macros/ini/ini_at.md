---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_at

Get key number I of a configuration, in file order, with its section, value and line number: for programs that want every setting (to list them, or to warn about unknown keys with the line they are on).

## Syntax
```nasm
ini_at H, I
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle from [[ini_load]] or [[ini_parse]] | register, `qword [mem]` |
| `I` | index, 0 to [[ini_count]] − 1 | immediate, register, `qword [mem]` |

## Result
- `rax` = section name (`""` before the first section), `rdx` = key, `rcx` = value: all NUL-terminated.
- `r8` = the line number of the value in the text (from 1; for a key given twice, the line of the later value, the one that counts).
- `rax` = `rdx` = `rcx` = `r8` = 0 when `I` is out of range.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_at.asm - list every setting, section by section
%include "ini.inc"
%include "fmt.inc"

section .rodata
text:   db "user = ted", 10
        db "[server]", 10, "host = localhost", 10, "port = 80", 10
        db "[log]", 10, "file = /tmp/x.log", 10
        db "[server]", 10, "port = 8080", 10    ; replaces port, keeps its place
text_len equ $ - text

section .text
global _start
_start:
    ini_parse text, text_len
    or_die "parse"
    mov rbx, rax
    xor r12d, r12d
.each:
    ini_at rbx, r12
    test rax, rax
    jz .done
    print "line %d: %-7s %-5s = %s\n", r8, rax, rdx, rcx
    inc r12
    jmp .each
.done:
    ini_free rbx
    sys_exit 0
```
```text
$ ./build/ini_at
line 1:         user  = ted
line 3: server  host  = localhost
line 8: server  port  = 8080
line 6: log     file  = /tmp/x.log
```

## Notes
- Keys come in the order they first appear in the file (so line numbers need not be in order: see `port`). A key given again keeps its first place with the newest value; a section given again adds its keys to the first one.
- The strings belong to the handle (valid until [[ini_free]]).

## Under the hood
[[nk_ini_at]] reads entry `I` of the entry vector.

## See also
- [[ini_count]], [[ini_get]], [[ini.inc]]
