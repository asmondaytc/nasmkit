---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_get

Look a key up.

## Syntax
```nasm
map_get M, KEY
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `KEY` | a NUL-terminated string: a label, a register holding its address, or a `"literal"` | label, register, `qword [mem]`, string literal |

## Result
- `rax` = the value, `rdx` = 1 if the key is in the map.
- Absent key: `rax` = 0, `rdx` = 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_get.asm - rdx tells "absent" from "present with value 0"
%include "map.inc"
%include "fmt.inc"

section .bss
m:      resb Map_size

section .text
global _start
_start:
    map_init m
    map_set m, "zero", 0
    map_get m, "zero"
    print "zero:    value %d found %d\n", rax, rdx
    map_get m, "missing"
    print "missing: value %d found %d\n", rax, rdx
    map_free m
    sys_exit 0
```
```text
$ ./build/map_get
zero:    value 0 found 1
missing: value 0 found 0
```

## Notes
- Test `rdx`, not `rax`, when 0 is a possible value.
- Looking up never adds a key (unlike [[map_slot]]).

## Under the hood
[[nk_map_get]] → [[nk_map_getn]]: hash the key, probe from `hash & (cap-1)` until the key or an empty slot is found.

## See also
- [[map_getn]], [[map_set]], [[map_slot]], [[map.inc]]
