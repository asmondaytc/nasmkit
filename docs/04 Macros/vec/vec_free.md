---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_free

Release a vector's memory and leave it empty (still usable).

## Syntax
```nasm
vec_free V
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- The items' memory goes back to the heap; `.data`, `.len` and `.cap` become 0. `.esize` is kept, so the vector can be used again.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_free.asm - a vector inside a proc, released before returning
%include "proc.inc"
%include "vec.inc"
%include "fmt.inc"

section .text
global _start

proc sum_to, n                      ; builds 1..n in a vector, sums it
    uses rbx
    local v:32                      ; Vec_size bytes on the stack
    lea rax, [v]
    vec_init rax, 8
    mov rbx, 1
    .while rbx <= [n]
        lea rax, [v]
        vec_push rax, rbx
        inc rbx
    .endw
    xor eax, eax
    mov rcx, [v + Vec.data]
    mov rdx, [v + Vec.len]
    .while rdx > 0
        dec rdx
        add rax, [rcx + rdx*8]
    .endw
    mov rbx, rax
    lea rax, [v]
    vec_free rax                    ; the frame disappears at return
    return rbx
endproc

_start:
    invoke sum_to, 100
    print "1 + ... + 100 = %d\n", rax
    sys_exit 0
```
```text
$ ./build/vec_free
1 + ... + 100 = 5050
```

## Notes
- Free a vector before the memory holding its `Vec` header disappears, as in the example where the header is a [[local]] in a [[proc]] frame.
- Items that are pointers to other heap blocks are **not** freed: free them first if the vector owns them.
- Freeing twice is harmless (the second time `.data` is 0).

## Under the hood
[[nk_vec_free]] calls [[nk_mem_free]] on `.data` and zeroes the fields.

## See also
- [[vec_clear]], [[vec_init]], [[mem_free]], [[vec.inc]]
