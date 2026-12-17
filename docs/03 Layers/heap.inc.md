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

**Small blocks (up to 2048 bytes)** come from 8 size classes: 16, 32, 64, 128, 256, 512, 1024, 2048 bytes. A request is rounded up to the next class. Each class has a free list. A freed block does not go onto it at once: it first waits in a **holding area** of 1 MiB (all classes together, oldest out first), filled with the byte 0xDD. When it leaves, the fill and the tag are checked, so a write through a stale pointer during that time is reported (`a block was written after mem_free`), and only then is it put on its class's free list (its first 8 bytes become the link). Popping from a list and pushing onto it are a few instructions; the fill and the check cost about as much as one [[mem_set]] of the block. When a class's list is empty, a new block is carved from the current 64 KiB **chunk**; when the chunk is used up, the next 64 KiB of a reserved small-block area is taken (see *Pitfalls*). Small blocks are never returned to the kernel, only reused.

**Big blocks (over 2048 bytes)** are rounded up to whole pages and come from a reserved address region, each followed by an inaccessible guard page; an address is never handed out twice (see *Pitfalls* below). [[mem_free]] gives the memory back and removes all access; [[mem_realloc]] to a bigger size makes a new block and copies.

**Every block has a 16-byte header** right before the address you get:

| Offset | Contents |
|---|---|
| `[p - 16]` | capacity: usable bytes ([[mem_size]]) |
| `[p - 8]` | tag: the text `NKLIVE` in the high bytes plus the class number (0–7; 0xFF for a big block, 0xFE for a big block with a plain mapping of its own) |

A freed block's tag becomes `NKFREED`. [[mem_free]] and [[mem_realloc]] check the tag first: freeing a block twice, or freeing an address that never came from [[mem_alloc]], prints a message and stops the program with `SIGABRT` instead of silently corrupting the free lists:

```text
nasmkit: mem_free/mem_realloc: block already freed (double free): 0x7ff18e7f2010
nasmkit: mem_free/mem_realloc: not a block from mem_alloc: 0x404010
```

Under gdb the program stops at the bad call; `bt` shows the caller. With [[crash_report]] the report names the line.

## Debug mode: NK_HEAP_DEBUG=1

Run a program with `NK_HEAP_DEBUG=1` in its environment and **every** block, small ones too, gets pages of its own, placed so that its last byte touches an inaccessible guard page (the technique of Electric Fence). Nothing has to be rebuilt:

```text
$ NK_HEAP_DEBUG=1 ./build/prog
nasmkit: NK_HEAP_DEBUG=1: every block on its own pages (slow; much more memory)

*** crash: SIGSEGV (invalid memory access) at address 0x7e8d96800fc5
  at prog.asm:42 in _start
      42 |         mov byte [r12 + 5], 1           ; BUG: use after free
```

| Bug | Normal mode | `NK_HEAP_DEBUG=1` |
|---|---|---|
| double free | reported, unless 1 MiB of other small blocks was freed in between (small blocks); always (big blocks) | always reported |
| write to a freed block | reported later, when the block leaves the holding area (small); crash at the write (big) | crash at the write |
| read of a freed block | not noticed (small); crash at the read (big) | crash at the read |
| write past the end | noticed only if it damages the next block's header (small); crash past the last page (big) | crash at the first byte past the block (after rounding the size up to 16) |
| write before the start | damages the block's own header: reported at [[mem_free]] | the same |

The cost: each block takes at least one page (4 KiB) of memory and two kernel memory mappings, and allocating and freeing make system calls, so a program that allocates a lot runs several times slower. Use it to find a bug, then run normally. The mode is read once, at the first allocation, from `/proc/self/environ`, so it works in `_start` programs without [[args_init]]. Programs that keep tens of thousands of blocks alive may reach the kernel's mapping limit (`vm.max_map_count`, usually 65530); blocks beyond it get plain mappings without the guard.

## Pitfalls

- **Check for 0.** [[mem_alloc]] returns 0 when memory runs out. ([[vec.inc]] and [[map.inc]] check for you and stop the program.)
- **Never mix allocators.** In a libc program `malloc` and `mem_alloc` both work, but a `mem_alloc` block must go to [[mem_free]] and a `malloc` block to `free`.
- **Use after free.** A freed small block (up to 2048 bytes) is filled with 0xDD and held back until 1 MiB of other small blocks has been freed; a write to it in that time is reported when it leaves the holding area, a read is not noticed, and after that it can be handed out again. A freed big block can never be used again by mistake: its addresses are never reused and have no access, so a read or write through a stale pointer crashes at once (SIGSEGV, with a [[crash_report]] pointing at the line), and freeing it again is always reported; see [[mem_free]]. To catch every use after free at the faulty instruction, run with `NK_HEAP_DEBUG=1` (above). Clear pointers you free.
- **Running off the end of a big block** crashes at once too: each big block is followed by an inaccessible guard page. (Within the last page, up to 4095 bytes past the requested size, the overrun lands in unused room and is not noticed.)
- **How big blocks are kept:** nasmkit reserves 1 TiB of *addresses* (no memory) at the first big allocation and hands blocks out from it in increasing order; `ps` and `top` show this as a large VSZ, which costs nothing. Each live big block takes two of the kernel's memory mappings (`vm.max_map_count`, usually 65530); past that limit, or under a small `ulimit -v`, big blocks fall back to plain mappings with the weaker checks.
- **Writing before or after a block** damages a neighbour's header; the damage shows up later, at a [[mem_free]], as "not a block from mem_alloc".
- **Thread-safe** once a thread has been started with [[thread_start]]: every call then takes one lock (about 50 ns more); before that there is no locking at all.
- **Small blocks** come from one reserved area of addresses (64 GiB, memory only when used), so [[mem_free]] checks a pointer with two comparisons; a small `mem_alloc` + `mem_free` pair takes about 20 ns. If the area cannot be reserved (`ulimit -v`, strict overcommit), each chunk gets its own mapping and a pointer is checked with the `mincore` system call instead.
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
