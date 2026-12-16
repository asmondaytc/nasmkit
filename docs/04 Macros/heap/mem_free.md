---
tags: [macro, layer/heap]
layer: "[[heap.inc]]"
---
# mem_free

Give a block from [[mem_alloc]] back. The nasmkit counterpart of `free`, with a safety check.

## Syntax
```nasm
mem_free PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | a block from [[mem_alloc]], [[mem_alloc_zero]] or [[mem_realloc]], or 0 | register, `qword [mem]` |

## Result
- The block can be handed out again by a later [[mem_alloc]]. `PTR` = 0 does nothing.
- If `PTR` was **already freed**, or is **not a block from mem_alloc**, a message goes to stderr and the program is stopped with `SIGABRT` (exit status 134).
- A big block (over 2048 bytes) gets its own pages. When it is freed its memory goes back to the system at once, but its addresses stay reserved, with no access allowed, for the next 4096 big-block frees (a *quarantine*). So a second free is reported as a double free even if other blocks were allocated in between, and any read or write through the stale pointer crashes immediately with SIGSEGV instead of corrupting another block. Only a pointer freed more than 4096 big frees ago can go unnoticed; set pointers to 0 after freeing (`mem_free 0` is allowed).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
The second `mem_free` of the same block is caught:

```nasm
; mem_free.asm - freeing twice is caught, not silently ignored
%include "heap.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mem_alloc 32
    mov rbx, rax
    mem_free rbx
    print "freed once\n"
    mem_free 0                      ; nothing: allowed
    mem_free rbx                    ; BUG: second free
    print "never printed\n"
    sys_exit 0
```
```text
$ ./build/mem_free
freed once
nasmkit: mem_free/mem_realloc: block already freed (double free): 0x7ff18e7f2010
(exit status 134: killed by SIGABRT)
```

## Notes
- After `mem_free`, the block's first 8 bytes are overwritten (they link the free list): reading a freed block gives garbage. Set your pointer to 0 after freeing if it might be used again.
- The check catches the common mistakes (double free, freeing a pointer into the middle of a block, freeing a `.bss` or stack address). It cannot catch everything: if the memory just before a bad pointer happens to look like a live header, or the program wrote past the end of the previous block, damage can still go unnoticed.
- The other message is `nasmkit: mem_free/mem_realloc: not a block from mem_alloc: 0x…`.
- Under gdb, `SIGABRT` stops the program at the bad free: `bt` shows where it came from.
- To free a linked structure, read the link **before** freeing the node (see the [[heap.inc]] example).

## Under the hood
[[nk_mem_free]] reads the tag at `[PTR - 8]`. A live small block is pushed on its class's free list and tagged as freed; a big block is unmapped with [[sys_munmap]].

## See also
- [[mem_alloc]], [[mem_realloc]]
- [[Debugging with edb and gdb]], [[heap.inc]]
