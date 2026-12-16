---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_set

Store a value under a key, adding the key or replacing its value.

## Syntax
```nasm
map_set M, KEY, VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `KEY` | a NUL-terminated string: a label, a register holding its address, or a `"literal"` | label, register, `qword [mem]`, string literal |
| `VALUE` | any 64-bit value: a number, a pointer | register, immediate, label, `qword [mem]` |

## Result
- The key maps to `VALUE`. A new key is **copied** into the map, so the caller's string may change or go away afterwards.
- Running out of memory stops the program with `nasmkit: out of memory (vec)` (the collections share one message), exit status 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_set.asm - store, overwrite, read back
%include "map.inc"
%include "fmt.inc"

section .bss
ages:   resb Map_size

section .text
global _start
_start:
    map_init ages
    map_set ages, "alice", 31
    map_set ages, "bob", 27
    map_set ages, "alice", 32       ; same key: value replaced
    map_get ages, "alice"
    mov rbx, rax
    print "alice %d, %d keys\n", rbx, qword [ages + Map.count]
    map_free ages
    sys_exit 0
```
```text
$ ./build/map_set
alice 32, 2 keys
```

## Notes
- Values are plain qwords. To store more per key, store a pointer to a block (from [[mem_alloc]]) or an index into a [[vec.inc|vector]].
- Keys are compared byte by byte, case-sensitive: `"Bob"` and `"bob"` are different keys.
- For keys that are pieces of a larger string (tokens), use [[map_setn]].

## Under the hood
[[nk_map_set]] measures the key and continues as [[nk_map_setn]]: [[map_slotn]] finds or adds the key, then the value is stored.

## See also
- [[map_get]], [[map_setn]], [[map_slot]], [[map.inc]]
