---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_count

How many keys a configuration has, in all sections together.

## Syntax
```nasm
ini_count H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle from [[ini_load]] or [[ini_parse]] | register, `qword [mem]` |

## Result
- `rax` = number of distinct keys (a key given twice in a section counts once).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_count.asm - count the keys
%include "ini.inc"
%include "fmt.inc"

section .rodata
text:   db "a = 1", 10, "[s]", 10, "b = 2", 10, "c = 3", 10
        db "b = 4", 10                          ; the same key again
        db "[t]", 10, "[s]", 10, "d = 5", 10    ; [s] again: one section
text_len equ $ - text

section .text
global _start
_start:
    ini_parse text, text_len
    or_die "parse"
    mov rbx, rax
    ini_count rbx
    print "%d keys\n", rax
    ini_free rbx
    sys_exit 0
```
```text
$ ./build/ini_count
4 keys
```

## Notes
- Sections with no keys (`[t]` above) are not counted and do not appear in [[ini_at]].

## Under the hood
[[nk_ini_count]] returns the length of the entry vector.

## See also
- [[ini_at]], [[ini.inc]]
