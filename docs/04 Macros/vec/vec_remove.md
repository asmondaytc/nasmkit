---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_remove

Delete item `I` from a vector, moving the items after it down one place so the order is kept.

## Syntax
```nasm
vec_remove V, I
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |
| `I` | index of the item to delete | register, immediate, `qword [mem]` |

## Result
- Items `I+1 …` move to `I …`, `[V + Vec.len]` shrinks by 1. An index at or past the end does nothing.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_remove.asm - delete from the middle, keeping order
%include "vec.inc"
%include "fmt.inc"

section .bss
v:      resb Vec_size

section .text
global _start
_start:
    vec_init v, 8
    xor ebx, ebx
.fill:
    vec_push v, rbx
    inc rbx
    cmp rbx, 6
    jb .fill
    vec_remove v, 2                 ; delete the item holding 2
    vec_remove v, 99                ; out of range: nothing happens
    mov r12, [v + Vec.data]
    xor ebx, ebx
.show:
    print "%d ", qword [r12 + rbx*8]
    inc rbx
    cmp rbx, [v + Vec.len]
    jb .show
    print "(len %d)\n", qword [v + Vec.len]
    vec_free v
    sys_exit 0
```
```text
$ ./build/vec_remove
0 1 3 4 5 (len 5)
```

## Notes
- The cost is proportional to the number of items after `I`. Removing many items from a large vector is cheaper from the end backwards, or by building a new vector of the items to keep.
- When removing while walking the vector, go **backwards** (from `len - 1` down to 0): removing item `i` moves later items, but not earlier ones. See [[Recipe - Dynamic Arrays]].
- If the order does not matter, a faster removal is: copy the last item over item `I`, then [[vec_pop]].

## Under the hood
[[nk_vec_remove]] moves the tail with [[nk_mem_copy]] (overlap-safe) and decrements `len`.

## See also
- [[vec_pop]], [[vec_at]], [[vec.inc]]
