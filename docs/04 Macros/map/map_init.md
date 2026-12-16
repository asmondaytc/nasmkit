---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_init

Make an empty hash map (string keys → 64-bit values). Memory is allocated with the first key.

## Syntax
```nasm
map_init M
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- `[M + Map.count]` = 0, no slots yet.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_init.asm - an empty map costs nothing until the first key
%include "map.inc"
%include "fmt.inc"

section .bss
m:      resb Map_size               ; the 32-byte Map header

section .text
global _start
_start:
    map_init m
    print "count %d cap %d slots %p\n", qword [m + Map.count], qword [m + Map.cap], qword [m + Map.slots]
    map_set m, "first", 1
    print "count %d cap %d\n", qword [m + Map.count], qword [m + Map.cap]
    map_free m
    sys_exit 0
```
```text
$ ./build/map_init
count 0 cap 0 slots 0x0
count 1 cap 16
```

## Notes
- A `Map` is 4 qwords: `.slots` (the table), `.cap` (number of slots, a power of two), `.count` (keys stored), `.used` (keys plus deleted-slot markers). `[M + Map.count]` is the one you normally read.
- A `Map` in `.bss` is all-zero, which is the same as an initialised one; calling `map_init` anyway makes the intent clear.
- Calling `map_init` on a map that holds keys leaks them: use [[map_free]] first.

## Under the hood
[[nk_map_init]] zeroes the four fields. The first insertion creates a 16-slot table.

## See also
- [[map_set]], [[map_slot]], [[map_free]], [[map.inc]]
