---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_del

Remove a key.

## Syntax
```nasm
map_del M, KEY
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `KEY` | a NUL-terminated string: a label, a register holding its address, or a `"literal"` | label, register, `qword [mem]`, string literal |

## Result
- `rax` = 1 if the key was there (it is gone now, and its copy freed), 0 if not. `[M + Map.count]` goes down by 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_del.asm - remove keys
%include "map.inc"
%include "fmt.inc"

section .bss
m:      resb Map_size

section .text
global _start
_start:
    map_init m
    map_set m, "keep", 1
    map_set m, "drop", 2
    map_del m, "drop"
    mov rbx, rax
    map_del m, "drop"               ; already gone
    print "first del %d, second del %d, %d key left\n", rbx, rax, qword [m + Map.count]
    map_get m, "drop"
    print "drop found: %d\n", rdx
    map_free m
    sys_exit 0
```
```text
$ ./build/map_del
first del 1, second del 0, 1 key left
drop found: 0
```

## Notes
- The slot becomes a **deleted marker** (a tombstone), so keys stored after it can still be found. Markers are cleared when the table is next rebuilt: when live keys and markers fill 3/4 of it, it doubles only if the live keys need the room, and otherwise is rebuilt at the same size. So adding and deleting keys forever keeps the table small.
- Removing keys while walking with [[map_next]] is fine (it only marks slots); adding keys while walking is not.

## Under the hood
[[nk_map_del]] → [[nk_map_deln]]: find the slot, free the key copy with [[nk_mem_free]], mark the slot deleted.

## See also
- [[map_deln]], [[map_set]], [[map.inc]]
