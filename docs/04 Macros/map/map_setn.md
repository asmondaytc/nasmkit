---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_setn

[[map_set]] with the key given as pointer + length: for keys that are pieces of a larger string.

## Syntax
```nasm
map_setn M, PTR, LEN, VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `PTR` | address of the key's first byte | label, register, `qword [mem]` |
| `LEN` | key length in bytes (no NUL needed) | register, immediate, `qword [mem]` |
| `VALUE` | the value | register, immediate, label, `qword [mem]` |

## Result
- As [[map_set]]: the `LEN` bytes at `PTR` are copied (with a NUL added, so the stored key prints with `%s`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_setn.asm - keys that are pieces of a larger string
%include "map.inc"
%include "fmt.inc"

section .rodata
line:   db "width=80 height=24"

section .bss
cfg:    resb Map_size

section .text
global _start
_start:
    map_init cfg
    lea rbx, [line]
    map_setn cfg, rbx, 5, 80        ; "width"
    lea rbx, [line + 9]
    map_setn cfg, rbx, 6, 24        ; "height"
    map_get cfg, "width"
    mov rbx, rax
    map_get cfg, "height"
    print "width %d height %d\n", rbx, rax
    map_free cfg
    sys_exit 0
```
```text
$ ./build/map_setn
width 80 height 24
```

## Notes
- [[next_token]], [[str_trim]] and [[read_line]] give exactly this pointer + length pair.
- `LEN` = 0 is a valid key: the empty string.

## Under the hood
[[nk_map_setn]]: [[nk_map_slotn]], then the store.

## See also
- [[map_set]], [[map_getn]], [[map_slotn]], [[map.inc]]
