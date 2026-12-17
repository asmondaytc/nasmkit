---
tags: [macro, layer/heap]
layer: "[[heap.inc]]"
---
# mem_alloc

Get a block of memory of at least the requested size, without the C library. The nasmkit counterpart of `malloc`.

## Syntax
```nasm
mem_alloc SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `SIZE` | bytes needed (0 is allowed and gives a 16-byte block) | register, immediate, `equ` constant, `qword [mem]` |

## Result
- `rax` = address of the block, **16-byte aligned**, at least `SIZE` usable bytes. The contents are **not** cleared (use [[mem_alloc_zero]]).
- `rax` = 0 if the system has no memory left. Check it: `test rax, rax` / `jz`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mem_alloc.asm - get a block, use it, give it back
%include "heap.inc"
%include "fmt.inc"
%include "str.inc"

section .text
global _start
_start:
    mem_alloc 100                   ; at least 100 bytes
    test rax, rax
    jz .oom
    mov rbx, rax
    str_copy rbx, "allocated at run time", 100
    mem_size rbx
    mov r12, rax
    mov rax, rbx
    and rax, 15
    print "%s (usable %d bytes, address mod 16 = %d)\n", rbx, r12, rax
    mem_free rbx
    sys_exit 0
.oom:
    fail "out of memory"
```
```text
$ ./build/mem_alloc
allocated at run time (usable 128 bytes, address mod 16 = 0)
```

## Notes
- Blocks of up to 2048 bytes come from one of 8 **size classes** (16, 32, 64 … 2048 bytes), so the usable size is the request rounded up to the class: 100 bytes gives 128 ([[mem_size]] tells you). Larger blocks are rounded up to whole pages (header included) and are followed by an inaccessible guard page: 3000 bytes gives 4080.
- Every block has a hidden 16-byte header just before the address you get. Writing before the start of the block (`[rax - 8]`) destroys it, and the next [[mem_free]] stops the program with "not a block from mem_alloc".
- Thread-safe: once a thread has been started with [[thread_start]], every call takes one lock; before that there is no locking.
- Fast: a small `mem_alloc` + [[mem_free]] pair takes about 20 ns (small blocks come from one reserved address area, so [[mem_free]] can check a pointer without asking the kernel).
- In a program that uses libc, `malloc` and `mem_alloc` both work, but a block must go back to the allocator it came from: never `free` a `mem_alloc` block or `mem_free` a `malloc` block.
- Memory is never returned to the system for small blocks (freed ones are kept for reuse, after waiting in a 1 MiB holding area); a big block's memory goes back to the system at [[mem_free]].
- `NK_HEAP_DEBUG=1` in the environment gives every block pages of its own, so overruns and uses after free crash at the faulty line ([[heap.inc#Debug mode: NK_HEAP_DEBUG=1]]).

## Under the hood
Calls [[nk_mem_alloc]]: it picks the size class, pops a block from that class's free list or carves a new one from the current 64 KiB chunk (taking the next chunk of the reserved small-block area when it is used up), writes the header (capacity and a tag), and returns the address after the header. A big block is the next piece of a reserved address region, made accessible with [[sys_mprotect]]. See [[heap.inc]] for the full design.

## See also
- [[mem_free]], [[mem_realloc]], [[mem_alloc_zero]], [[mem_size]]
- [[alloc_pages]]: whole pages straight from the kernel
- [[Recipe - Allocate Memory]], [[heap.inc]]
