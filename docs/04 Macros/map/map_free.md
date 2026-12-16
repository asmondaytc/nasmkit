---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_free

Release everything a map holds: the copied keys and the table. The map is left empty and usable.

## Syntax
```nasm
map_free M
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- All keys and the slot table go back to the heap; `count`, `cap` and `slots` become 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_free.asm - release everything, then reuse the map
%include "map.inc"
%include "fmt.inc"

section .bss
m:      resb Map_size

section .text
global _start
_start:
    map_init m
    map_set m, "a", 1
    map_set m, "b", 2
    map_free m                      ; keys, slots: all released
    print "after free: count %d cap %d\n", qword [m + Map.count], qword [m + Map.cap]
    map_set m, "c", 3               ; usable again (it is empty)
    map_get m, "c"
    print "c = %d\n", rax
    map_free m
    sys_exit 0
```
```text
$ ./build/map_free
after free: count 0 cap 0
c = 3
```

## Notes
- Values are not freed: if they are pointers to blocks the map owns, walk the map with [[map_next]] and free them first.
- Key pointers obtained from [[map_next]] are invalid afterwards.

## Under the hood
[[nk_map_free]]: [[nk_mem_free]] on every live key and on the table, then [[nk_map_init]].

## See also
- [[map_init]], [[map_del]], [[mem_free]], [[map.inc]]
