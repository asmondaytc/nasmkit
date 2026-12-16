---
tags: [layer]
aliases: []
---
# heap.inc

Dynamic memory for programs that do not use the C library: get blocks of any size at run time and give them back. The nasmkit counterpart of `malloc`/`calloc`/`realloc`/`free`.

```nasm
%include "heap.inc"
```

Includes [[syscalls.inc]] and [[str.inc]] (so [[mem_copy]], [[mem_set]] and the other block helpers are there to fill and copy what you allocate). The runtime is `lib/heap.asm` in `libnasmkit.a`, linked automatically. Works with `ld` (no libc) and with `gcc` programs.

## Macros

| Macro | What it does |
|---|---|
| [[mem_alloc]] | a block of at least SIZE bytes, 16-byte aligned (0 = out of memory) |
| [[mem_alloc_zero]] | the same, filled with zeros |
| [[mem_realloc]] | resize a block, keeping its contents (may move) |
| [[mem_free]] | give a block back; double or invalid frees stop the program |
| [[mem_size]] | usable bytes in a block |

## How it works

**Small blocks (up to 2048 bytes)** come from 8 size classes: 16, 32, 64, 128, 256, 512, 1024, 2048 bytes. A request is rounded up to the next class. Each class has a free list: a freed block is pushed on it (its first 8 bytes become the link) and the next request of that class pops it again, so freeing and reusing is a few instructions. When a class's list is empty, a new block is carved from the current 64 KiB **chunk**; when the chunk is used up, a new one is mapped with [[sys_mmap]]. Small blocks are never returned to the kernel, only reused.

**Big blocks (over 2048 bytes)** each get their own `mmap`, rounded up to whole pages. [[mem_free]] unmaps them; [[mem_realloc]] grows them with `mremap`, which lets the kernel move the pages instead of copying the bytes.

**Every block has a 16-byte header** right before the address you get:

| Offset | Contents |
|---|---|
| `[p - 16]` | capacity: usable bytes ([[mem_size]]) |
| `[p - 8]` | tag: the text `NKLIVE` in the high bytes plus the class number (0–7, or 0xFF for a big block) |

A freed block's tag becomes `NKFREED`. [[mem_free]] and [[mem_realloc]] check the tag first: freeing a block twice, or freeing an address that never came from [[mem_alloc]], prints a message and stops the program with `SIGABRT` instead of silently corrupting the free lists:

```text
nasmkit: mem_free/mem_realloc: block already freed (double free): 0x7ff18e7f2010
nasmkit: mem_free/mem_realloc: not a block from mem_alloc: 0x404010
```

Under gdb the program stops at the bad call; `bt` shows the caller.

## Pitfalls

- **Check for 0.** [[mem_alloc]] returns 0 when memory runs out. ([[vec.inc]] and [[map.inc]] check for you and stop the program.)
- **Never mix allocators.** In a libc program `malloc` and `mem_alloc` both work, but a `mem_alloc` block must go to [[mem_free]] and a `malloc` block to `free`.
- **Use after free.** A freed small block (up to 2048 bytes) can be handed out again at once; its first 8 bytes are overwritten immediately. A freed big block can never be used again by mistake: its addresses are never reused and have no access, so a read or write through a stale pointer crashes at once (SIGSEGV, with a [[crash_report]] pointing at the line), and freeing it again is always reported; see [[mem_free]]. Clear pointers you free.
- **Running off the end of a big block** crashes at once too: each big block is followed by an inaccessible guard page. (Within the last page, up to 4095 bytes past the requested size, the overrun lands in unused room and is not noticed.)
- **How big blocks are kept:** nasmkit reserves 1 TiB of *addresses* (no memory) at the first big allocation and hands blocks out from it in increasing order; `ps` and `top` show this as a large VSZ, which costs nothing. Each live big block takes two of the kernel's memory mappings (`vm.max_map_count`, usually 65530); past that limit, or under a small `ulimit -v`, big blocks fall back to plain mappings with the weaker checks.
- **Writing before or after a block** damages a neighbour's header; the damage shows up later, at a [[mem_free]], as "not a block from mem_alloc".
- **Not thread-safe.** nasmkit programs are single-threaded.
- **Alignment** is 16 bytes, enough for SSE loads like [[MOVAPS]].

## A complete program

A linked list: each node is a 16-byte block. Note that the link is read **before** the node is freed.

```nasm
; heap_list.asm - a linked list built from mem_alloc blocks
%include "proc.inc"
%include "heap.inc"
%include "fmt.inc"

struc Node
  .next:  resq 1
  .value: resq 1
endstruc

section .bss
head:   resq 1                      ; first node (0 = empty list)

section .text
global _start

proc push_front, value              ; new node in front of the list
    mem_alloc Node_size
    .if rax == 0
        fail "out of memory"
    .endif
    mov rcx, [head]
    mov [rax + Node.next], rcx
    mov rcx, [value]
    mov [rax + Node.value], rcx
    mov [head], rax
endproc

proc free_all                       ; release every node
    uses rbx
    mov rbx, [head]
    .while rbx != 0
        mov rdi, [rbx + Node.next]  ; read next BEFORE freeing the node
        push rdi
        mem_free rbx
        pop rbx
    .endw
    mov qword [head], 0
endproc

_start:
    mov rbx, 1
.build:
    invoke push_front, rbx
    inc rbx
    cmp rbx, 5
    jbe .build
    mov rbx, [head]
.walk:
    test rbx, rbx
    jz .done
    print "%d -> ", qword [rbx + Node.value]
    mov rbx, [rbx + Node.next]
    jmp .walk
.done:
    print "end\n"
    invoke free_all
    sys_exit 0
```
```text
$ ./build/heap_list
5 -> 4 -> 3 -> 2 -> 1 -> end
```

## See also
- [[vec.inc]], [[map.inc]]: growable arrays and hash maps built on this heap
- [[alloc_pages]], [[sys_mmap]], [[sys_brk]]: memory straight from the kernel
- [[Recipe - Allocate Memory]], [[libnasmkit Routines]]
