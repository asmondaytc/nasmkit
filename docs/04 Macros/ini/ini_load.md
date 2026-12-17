---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_load

Read an INI-style configuration file. The result is a handle for [[ini_get]] and the other lookups, or an error with the line number of a bad line.

## Syntax
```nasm
ini_load PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | the file's path, NUL-terminated | "literal", label, register, `qword [mem]` |

## Result
- `rax` = the handle (free it with [[ini_free]]), or a negative error:
- `-errno` from opening or reading the file (`-ENOENT`: it does not exist), with `rdx` = 0,
- `-EINVAL` when a line is not valid, with `rdx` = its line number (from 1).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0, xmm1 (the searches it uses), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_load.asm - read a configuration file, report a bad line
%include "ini.inc"
%include "file.inc"
%include "fmt.inc"

section .rodata
conf:   db "; my program", 10
        db "name = demo", 10
        db "[server]", 10
        db "host = localhost", 10
        db "port = 8080        ; the default is 80", 10
        db 'motd = "  Welcome!  "', 10
        db "[log]", 10
        db "verbose = yes", 10
conf_len equ $ - conf
bad:    db "[server]", 10, "port = 1", 10, "oops", 10
bad_len equ $ - bad

section .text
global _start
_start:
    write_file "/tmp/app.conf", conf, conf_len
    or_die "write"
    ini_load "/tmp/app.conf"
    or_die "/tmp/app.conf"
    mov rbx, rax
    ini_get rbx, "server", "host"
    print "host = %s\n", rax
    ini_free rbx

    write_file "/tmp/bad.conf", bad, bad_len
    ini_load "/tmp/bad.conf"
    cmp rax, -EINVAL
    jne .other
    print "/tmp/bad.conf: line %d is not valid\n", rdx
    ini_load "/tmp/missing.conf"
.other:
    print "missing: rax = %d\n", rax
    sys_exit 0
```
```text
$ ./build/ini_load
host = localhost
/tmp/bad.conf: line 3 is not valid
missing: rax = -2
```

## Notes
- The syntax: `[section]` headers, `key = value` lines, `;` and `#` comments; details in [[ini.inc#The syntax]].
- `rdx` is clobbered by the next macro: save the line number at once (here it goes straight into [[print]]).
- The whole file is read into memory ([[read_file]]), parsed, and released; the handle keeps its own copy of the names and values.
- Out of memory stops the program with a message.

## Under the hood
[[nk_ini_load]] calls [[nk_read_file]], then [[nk_ini_parse]], then [[nk_free_file]].

## See also
- [[ini_parse]], [[ini_get]], [[ini_free]], [[Recipe - Read a Config File]], [[ini.inc]]
