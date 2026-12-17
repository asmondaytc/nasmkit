---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_next

Walk through every entry of a map.

## Syntax
```nasm
map_next M, ITER
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `ITER` | address of a qword holding the position; set it to 0 before the first call | label, register |

## Result
- `rax` = the key (the map's NUL-terminated copy), `rdx` = its value, `rcx` = key length; `ITER` moves on.
- At the end: `rax` = 0 (and `rdx`, `rcx` = 0).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_next.asm - walk every entry
%include "map.inc"
%include "fmt.inc"

section .bss
stock:  resb Map_size
iter:   resq 1

section .text
global _start
_start:
    map_init stock
    map_set stock, "apples", 12
    map_set stock, "pears", 7
    map_set stock, "plums", 30
    mov qword [iter], 0             ; start
    xor ebx, ebx                    ; total
.each:
    map_next stock, iter
    test rax, rax
    jz .done
    add rbx, rdx
    print "%-7s %3d  (key length %d)\n", rax, rdx, rcx
    jmp .each
.done:
    print "total   %3d\n", rbx
    map_free stock
    sys_exit 0
```
```text
$ ./build/map_next
apples   12  (key length 6)
plums    30  (key length 5)
pears     7  (key length 5)
total    49
```

## Notes
- **The order is arbitrary** (it follows the hash table, as in the example). To print sorted, copy the entries into a [[vec.inc|vector]] and sort it (see [[Recipe - Count Words with a Map]]), or pipe the output through `sort`.
- Do not add keys while walking: a [[map_set]] or [[map_slot]] (or their `n` forms) with a key that is not there yet may rebuild the table, and the walk would skip or repeat entries. For keys that exist they change only the value and never move anything, so changing values during a walk is fine (`map_slot M, rax` with the key just returned, then store through the address). Deleting ([[map_del]]) and reading ([[map_get]]) are fine too.
- The key pointer belongs to the map: do not change or free it; it stays valid until that key is deleted or the map freed.
- `rcx` is the third result: save it before calling another macro.

## Under the hood
[[nk_map_next]] scans slots from `*ITER`, skipping empty and deleted ones.

## See also
- [[map_get]], [[map_free]], [[map.inc]]
