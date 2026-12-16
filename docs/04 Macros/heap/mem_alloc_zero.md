---
tags: [macro, layer/heap]
layer: "[[heap.inc]]"
---
# mem_alloc_zero

Like [[mem_alloc]], but the block is filled with zeros. The nasmkit counterpart of `calloc`.

## Syntax
```nasm
mem_alloc_zero SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `SIZE` | bytes needed | register, immediate, `equ` constant, `qword [mem]` |

## Result
- `rax` = address of the block (16-byte aligned), with its first `SIZE` bytes set to 0; 0 if out of memory.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mem_alloc_zero.asm - a recycled block is not zero; alloc_zero is
%include "heap.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mem_alloc 64
    mov rbx, rax
    mov qword [rbx + 8], 0x1234     ; leave something behind
    mem_free rbx
    mem_alloc 64                    ; the same block comes back...
    mov rbx, rax
    print "mem_alloc:      second qword = 0x%x\n", qword [rbx + 8]
    mem_free rbx
    mem_alloc_zero 64               ; ...but alloc_zero clears it
    mov rbx, rax
    print "mem_alloc_zero: second qword = 0x%x\n", qword [rbx + 8]
    mem_free rbx
    sys_exit 0
```
```text
$ ./build/mem_alloc_zero
mem_alloc:      second qword = 0x1234
mem_alloc_zero: second qword = 0x0
```

## Notes
- Fresh memory from the kernel is already zero, but a block that was freed and handed out again still holds its old contents (and its first 8 bytes held the free-list link). Use `mem_alloc_zero` whenever code relies on zero-initialised fields: counters, pointers that must start as 0, struct flags.
- Only the requested `SIZE` bytes are cleared, not the rounding slack after them.

## Under the hood
[[nk_mem_alloc_zero]] calls [[nk_mem_alloc]], then [[nk_mem_set]] over `SIZE` bytes.

## See also
- [[mem_alloc]], [[mem_set]], [[vec_add]] (also gives zeroed items)
- [[heap.inc]]
