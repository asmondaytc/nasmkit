---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_get

Look up a value by section and key.

## Syntax
```nasm
ini_get H, SEC, KEY
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle from [[ini_load]] or [[ini_parse]] | register, `qword [mem]` |
| `SEC` | section name; `""` or 0 for the keys before the first `[section]` | "literal", label, register, `qword [mem]` |
| `KEY` | key name | "literal", label, register, `qword [mem]` |

## Result
- `rax` = the value, a NUL-terminated string (perhaps empty), or 0 if the section or key does not exist.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_get.asm - values, an empty one, a missing one
%include "ini.inc"
%include "fmt.inc"

section .rodata
text:   db "name = demo", 10
        db "[server]", 10
        db "host = localhost   ; a comment", 10
        db 'motd = "  Welcome; come in  "', 10
        db "path = /var/www#1", 10
        db "empty =", 10
        db "host = example.org", 10         ; a second time: this one wins
text_len equ $ - text

section .text
global _start
_start:
    ini_parse text, text_len
    or_die "parse"
    mov rbx, rax
    ini_get rbx, "", "name"
    print "name  [%s]\n", rax
    ini_get rbx, "server", "host"
    print "host  [%s]\n", rax
    ini_get rbx, "server", "motd"
    print "motd  [%s]\n", rax
    ini_get rbx, "server", "path"
    print "path  [%s]\n", rax
    ini_get rbx, "server", "empty"
    print "empty [%s]\n", rax
    ini_get rbx, "Server", "host"       ; names are case-sensitive
    print "Server/host: %p\n", rax
    ini_free rbx
    sys_exit 0
```
```text
$ ./build/ini_get
name  [demo]
host  [example.org]
motd  [  Welcome; come in  ]
path  [/var/www#1]
empty []
Server/host: 0x0
```

## Notes
- The string belongs to the handle: it stays valid until [[ini_free]]. Copy it if you need it longer.
- An empty value (`key =`) gives a pointer to an empty string, not 0: test `byte [rax]` if empty should mean "not set".
- Section and key names are compared byte for byte (case-sensitive).
- Looking up is a hash lookup ([[map_get]]) for the section and one for the key: cheap enough to do whenever the value is needed.

## Under the hood
[[nk_ini_get]] finds the section's key map, then the entry.

## See also
- [[ini_get_num]], [[ini_get_bool]], [[ini_at]], [[ini.inc]]
