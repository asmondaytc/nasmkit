---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_pop

Remove the last item of a vector and get its address: a vector used as a stack.

## Syntax
```nasm
vec_pop V
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- `rax` = address of the item that was last, or 0 if the vector was empty. `[V + Vec.len]` shrinks by 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_pop.asm - a vector as a stack
%include "vec.inc"
%include "fmt.inc"

section .bss
stack:  resb Vec_size

section .text
global _start
_start:
    vec_init stack, 8
    vec_push stack, 1
    vec_push stack, 2
    vec_push stack, 3
.pop:
    vec_pop stack
    test rax, rax
    jz .empty
    print "popped %d, %d left\n", qword [rax], qword [stack + Vec.len]
    jmp .pop
.empty:
    print "empty\n"
    vec_free stack
    sys_exit 0
```
```text
$ ./build/vec_pop
popped 3, 2 left
popped 2, 1 left
popped 1, 0 left
empty
```

## Notes
- The popped item's memory is still there: read it at once. It is valid until the next [[vec_add]] or [[vec_push]], which reuses the slot.
- The capacity is kept: popping never frees memory.

## Under the hood
[[nk_vec_pop]]: `len - 1`, then the address of that item.

## See also
- [[vec_push]], [[vec_remove]], [[vec_clear]], [[vec.inc]]
