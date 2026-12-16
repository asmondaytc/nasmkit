---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_push

Append a value (a number or pointer) to a vector, growing it when needed.

## Syntax
```nasm
vec_push V, VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |
| `VALUE` | the value to store: its low `esize` bytes (at most 8) are written | register, immediate, label, `qword [mem]` |

## Result
- The value is stored as the new last item; `[V + Vec.len]` grows by 1.
- `rax` = address of the new item.
- Out of memory: the program stops with `nasmkit: out of memory (vec)` (exit status 1).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_push.asm - collect squares, then walk the items
%include "vec.inc"
%include "fmt.inc"

section .bss
sq:     resb Vec_size

section .text
global _start
_start:
    vec_init sq, 8
    mov rbx, 1
.fill:
    mov rax, rbx
    imul rax, rbx
    vec_push sq, rax                ; rax = address of the new item
    inc rbx
    cmp rbx, 10
    jbe .fill
    ; walk: data pointer + index * 8
    mov r12, [sq + Vec.data]
    xor ebx, ebx
.show:
    print "%d ", qword [r12 + rbx*8]
    inc rbx
    cmp rbx, [sq + Vec.len]
    jb .show
    print "\n"
    vec_free sq
    sys_exit 0
```
```text
$ ./build/vec_push
1 4 9 16 25 36 49 64 81 100
```

## Notes
- For items bigger than 8 bytes (structs), use [[vec_add]] and fill the fields.
- **Adding can move the data.** When the vector is full, its memory is reallocated and `[V + Vec.data]` may change. Any address you kept from [[vec_at]], [[vec_add]] or `vec_push` is invalid after the next add: read `[V + Vec.data]` again or ask [[vec_at]] again.
- Item `i` is at `[V + Vec.data] + i * esize`; for 8-byte items `[data + i*8]`, as in the example.
- A string literal is a pointer: `vec_push names, "bob"` stores the address of the text "bob" (see [[How Macro Arguments Are Passed]]).

## Under the hood
[[nk_vec_push]] calls [[nk_vec_add]] (grow if `len = cap`, then a zeroed slot) and copies the value byte by byte.

## See also
- [[vec_add]], [[vec_at]], [[vec_pop]], [[vec.inc]]
