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
- **Big blocks (over 2048 bytes) are checked completely.** Their addresses are never handed out twice: freeing one gives its memory back to the system at once but keeps its addresses reserved with no access, and a bitmap records which big blocks are live. So a second free is always reported as a double free, however much was allocated in between, and any read or write through the stale pointer crashes immediately (SIGSEGV, with a [[crash_report]] naming the line). Only if the process has no spare address space (a small `ulimit -v`) do big blocks fall back to plain mappings, and then a double free is caught only until the address is reused.
- **Small blocks are held back before they are reused**: a freed small block waits until 1 MiB of other small blocks has been freed, filled with the byte 0xDD. So a second free is reported unless that much was freed in between, and a write through the stale pointer is reported when the block leaves the holding area (`nasmkit: a block was written after mem_free`). Set pointers to 0 after freeing (`mem_free 0` is allowed).
- **To catch everything at the faulty line**, run the program with `NK_HEAP_DEBUG=1`: every block gets pages of its own, so every use after free, double free and overrun crashes or is reported where it happens. See [[heap.inc#Debug mode: NK_HEAP_DEBUG=1]].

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
- After `mem_free`, a small block is filled with 0xDD bytes (and later its first 8 bytes link the free list), and a big block has no memory behind it any more: reading a freed small block gives garbage, reading a freed big block crashes. Set your pointer to 0 after freeing if it might be used again.
- The check catches the common mistakes (double free, freeing a pointer into the middle of a block, freeing a `.bss` or stack address). It cannot catch everything: if the memory just before a bad pointer happens to look like a live header, or the program wrote past the end of the previous block, damage can still go unnoticed.
- The other message is `nasmkit: mem_free/mem_realloc: not a block from mem_alloc: 0x…`.
- Under gdb, `SIGABRT` stops the program at the bad free: `bt` shows where it came from.
- To free a linked structure, read the link **before** freeing the node (see the [[heap.inc]] example).

## Under the hood
[[nk_mem_free]] checks the pointer and reads the tag at `[PTR - 8]`. A live small block is tagged as freed, filled with 0xDD and put at the end of the holding area; the oldest held block leaves it, is checked and goes onto its class's free list. A big block's pages go back to the system ([[sys_madvise]] `MADV_DONTNEED`) and lose all access ([[sys_mprotect]] `PROT_NONE`), and its live bit is cleared; a big block with a plain mapping of its own is unmapped with [[sys_munmap]].

## See also
- [[mem_alloc]], [[mem_realloc]]
- [[Debugging with edb and gdb]], [[heap.inc]]
