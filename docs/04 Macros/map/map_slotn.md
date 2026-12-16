---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_slotn

[[map_slot]] with the key given as pointer + length: the address of the value, adding the key with value 0 if new.

## Syntax
```nasm
map_slotn M, PTR, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `PTR` | address of the key's first byte | label, register, `qword [mem]` |
| `LEN` | key length in bytes (no NUL needed) | register, immediate, `qword [mem]` |

## Result
- `rax` = address of the value, `rdx` = 1 if the key was new.
- Running out of memory stops the program with `nasmkit: out of memory (vec)` (the collections share one message), exit status 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_slotn.asm - first time or seen before? (rdx = 1 when new)
%include "map.inc"
%include "str.inc"
%include "fmt.inc"

section .data
cursor: dq list
list:   db "b,a,b,c,a,b", 0

section .bss
seen:   resb Map_size

section .text
global _start
_start:
    map_init seen
.next:
    next_token cursor, ","
    test rax, rax
    jz .done
    mov rbx, rax
    mov r12, rdx
    map_slotn seen, rbx, r12
    inc qword [rax]
    mov r13, [rax]
    print "%S: seen %d time(s)\n", rbx, r12, r13
    jmp .next
.done:
    print "%d different\n", qword [seen + Map.count]
    map_free seen
    sys_exit 0
```
```text
$ ./build/map_slotn
b: seen 1 time(s)
a: seen 1 time(s)
b: seen 2 time(s)
c: seen 1 time(s)
a: seen 2 time(s)
b: seen 3 time(s)
3 different
```

## Notes
- The standard word-count loop: `next_token` → `map_slotn counts, rax, rdx` → `inc qword [rax]` (see [[Recipe - Count Words with a Map]]).
- `rdx` = 1 tells "first time seen" without a separate lookup: useful for removing duplicates.
- The address stays valid until a **new** key is added to this map: only then can the table grow and move its entries. Existing keys never trigger growth.

## Under the hood
[[nk_map_slotn]]: hash the key and look it up; if it is there, return its value's address. Only for a new key: if `(used + 1) * 4 > cap * 3` the table doubles (rehashing every key and dropping deleted markers), then the key is copied into the first free or deleted slot.

## See also
- [[map_slot]], [[map_getn]], [[map.inc]]
