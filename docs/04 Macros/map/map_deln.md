---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_deln

[[map_del]] with the key given as pointer + length.

## Syntax
```nasm
map_deln M, PTR, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `PTR` | address of the key's first byte | label, register, `qword [mem]` |
| `LEN` | key length in bytes (no NUL needed) | register, immediate, `qword [mem]` |

## Result
- `rax` = 1 if the key was removed, 0 if it was not there.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_deln.asm - delete with a pointer + length key
%include "map.inc"
%include "fmt.inc"

section .rodata
names:  db "annabel"

section .bss
m:      resb Map_size

section .text
global _start
_start:
    map_init m
    map_set m, "ann", 1
    map_set m, "annabel", 2
    lea rbx, [names]
    map_deln m, rbx, 3              ; "ann": only the first 3 bytes
    map_get m, "annabel"
    mov rbx, rax
    map_get m, "ann"
    print "annabel %d, ann found %d, %d key(s)\n", rbx, rdx, qword [m + Map.count]
    map_free m
    sys_exit 0
```
```text
$ ./build/map_deln
annabel 2, ann found 0, 1 key(s)
```

## Notes
- The length matters: in the example only the first 3 bytes of "annabel" are the key, so "ann" is removed and "annabel" stays.

## Under the hood
[[nk_map_deln]].

## See also
- [[map_del]], [[map_setn]], [[map.inc]]
