---
tags: [macro, layer/heap]
layer: "[[heap.inc]]"
---
# mem_realloc

Change the size of a block, keeping its contents. The block may move. The nasmkit counterpart of `realloc`.

## Syntax
```nasm
mem_realloc PTR, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | a block from [[mem_alloc]] (or 0) | register, `qword [mem]` |
| `SIZE` | the new size in bytes | register, immediate, `qword [mem]` |

## Result
- `rax` = the block's address after resizing: the same address if it still fits, otherwise a new block holding the old contents (the old one is freed).
- `PTR` = 0: same as `mem_alloc SIZE`.
- `SIZE` = 0: frees `PTR` and gives `rax` = 0.
- `rax` = 0 if out of memory; `PTR` is then **unchanged and still valid**.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A buffer that grows while text is appended to it. The first call gets `PTR` = 0, which makes it a plain allocation:

```nasm
; mem_realloc.asm - grow a buffer while appending to it
%include "heap.inc"
%include "fmt.inc"

section .text
global _start
_start:
    xor ebx, ebx                    ; buffer (0 = none yet)
    xor r12d, r12d                  ; bytes used
    xor r13d, r13d                  ; capacity
.add:
    cmp r12, r13
    jb .room
    lea r13, [r13*2 + 16]           ; grow: 16, 48, 112, ...
    mem_realloc rbx, r13            ; rbx = 0 the first time: plain alloc
    test rax, rax
    jz .oom
    mov rbx, rax
    print "capacity %3d at %p\n", r13, rbx
.room:
    mov rax, r12
    and eax, 15
    add al, 'a'
    mov [rbx + r12], al             ; append one letter
    inc r12
    cmp r12, 100
    jb .add
    print "first 20: %.20S\n", rbx, r12
    mem_free rbx
    sys_exit 0
.oom:
    fail "out of memory"
```
```text
$ ./build/mem_realloc
capacity  16 at 0x7f99cd49d010
capacity  48 at 0x7f99cd49d030
capacity 112 at 0x7f99cd49d080
first 20: abcdefghijklmnopabcd
```

## Notes
- **Always use the returned address.** After a move, `PTR` points to freed memory. Keep the result in the same register or variable: `mem_realloc rbx, r13` / `mov rbx, rax` (after checking for 0).
- Growing inside the current capacity (see [[mem_size]]) costs nothing: the block stays.
- Shrinking never moves the block and keeps the capacity.
- A small block that has to grow is copied into a bigger class (or a big block); a big block (over 2048 bytes) that grows gets a new block and the contents are copied (big-block addresses are never reused, so the old one cannot simply be extended); only a big block with a plain mapping of its own (the fallback when address space is short) is resized by the kernel with `mremap`.
- Growing by doubling (as in the example) keeps the total copying cost proportional to the final size. [[vec.inc]] does this for you.

## Under the hood
[[nk_mem_realloc]]: checks the block's tag, returns it unchanged if `SIZE` fits, uses `mremap(MREMAP_MAYMOVE)` only for a fallback big block with a mapping of its own, and otherwise allocates a new block, copies the old capacity with [[nk_mem_copy]] and frees the old block.

## See also
- [[mem_alloc]], [[mem_free]], [[mem_size]]
- [[vec_push]]: a growing array without managing the size yourself
- [[heap.inc]]
