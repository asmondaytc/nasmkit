---
tags: [recipe, layer/syscalls, layer/heap, memory]
---
# Recipe - Allocate Memory

**Goal:** get memory for data whose size is fixed, known only at run time, or growing, without libc's `malloc`.

| Need | Use | Freed by |
|---|---|---|
| fixed size, known when writing the program | `.bss` (`resb`, `resq`) | never needs freeing |
| many blocks of any size at run time (the usual case) | the kit's heap: [[mem_alloc]], [[mem_alloc_zero]], [[mem_realloc]] ([[heap.inc]]) | [[mem_free]] |
| a list of items, text that grows | [[vec.inc]], [[buf.inc]] (they use the heap) | [[vec_free]], [[buf_free]] |
| large blocks straight from the kernel | [[alloc_pages]] (an `mmap`) | [[sys_munmap]] |
| a block that grows | `mmap` + [[sys_mremap]] | [[sys_munmap]] |
| a classic heap end you move yourself | [[sys_brk]] | moving the break back |
| in a `main` program, if you prefer | libc `malloc` / `free` via [[ccall]] | `free` |

Most programs need only the first two rows: `.bss` for what has a fixed size and [[heap.inc]] for the rest. The heap works in `_start` and `main` programs alike, catches double frees and writes after free, and is safe from several threads ([[thread.inc]]). The rest of this recipe shows what is underneath: the system calls that give memory.

## The kit's heap

```nasm
; heapdemo.asm - small blocks from the kit's heap: mem_alloc, mem_realloc, mem_free
%include "io.inc"
%include "heap.inc"

section .text
global _start
_start:
    mem_alloc 16                        ; rax = 16 bytes (not zeroed), or 0
    test rax, rax
    jz .no_memory
    mov rbx, rax                        ; rbx = the block (survives the macros)
    mov qword [rbx], 1
    mov qword [rbx + 8], 2
    mem_realloc rbx, 4096               ; grow it: contents kept, may move
    test rax, rax
    jz .no_memory
    mov rbx, rax                        ; use the new address from now on
    mov qword [rbx + 4088], 3
    mem_size rbx                        ; rax = usable bytes (>= 4096)
    mov r12, rax
    print_lit "first = "
    print_udec qword [rbx]
    print_lit ", last = "
    print_udec qword [rbx + 4088]
    print_lit ", usable bytes = "
    print_udec r12
    print_nl
    mem_free rbx                        ; give it back
    sys_exit 0
.no_memory:
    fail "out of memory"
```
```text
first = 1, last = 3, usable bytes = 8176
```

[[mem_alloc]] returns 0 (not `-errno`) when memory runs out, so test with `test rax, rax`, not [[or_die]]. Blocks are 16-byte aligned. A small `mem_alloc` + `mem_free` pair costs about 20 ns; big blocks get their own pages. `NK_HEAP_DEBUG=1` in the environment puts every block on its own pages, so a write past the end or after the free crashes at the faulty line ([[heap.inc]]).

## Underneath: three ways without the heap

```nasm
; memory.asm - three ways to get memory without libc
%include "io.inc"

%define TABLE_LEN  1000                 ; fixed size: .bss
%define BIG        (8 * 1024 * 1024)    ; 8 MiB: mmap
%define HEAP_STEP  4096                 ; grow the program break

section .bss
table:  resq TABLE_LEN          ; 1: zero-filled at start, costs nothing in the file

section .text
global _start
_start:
    ; ---- 1. .bss: size known when you write the program ----
    mov qword [table + 8*(TABLE_LEN-1)], 42
    print_lit "bss: last entry = "
    print_udec qword [table + 8*(TABLE_LEN-1)]
    print_nl

    ; ---- 2. alloc_pages / mmap: any size, at run time ----
    alloc_pages BIG                     ; rax = address or -errno
    or_die "alloc_pages"
    mov r12, rax                        ; r12 = 8 MiB of zeroed memory
    ; fill it with qwords 0, 1, 2, ... and add them up
    xor ecx, ecx
.fill:
    mov [r12 + rcx*8], rcx
    inc rcx
    cmp rcx, BIG / 8
    jb .fill
    xor eax, eax
    xor ecx, ecx
.sum:
    add rax, [r12 + rcx*8]
    inc rcx
    cmp rcx, BIG / 8
    jb .sum
    mov r13, rax
    print_lit "mmap: sum of 0..1048575 = "
    print_udec r13
    print_nl
    sys_munmap r12, BIG                 ; give it back: same address and length
    or_die "munmap"

    ; ---- 3. brk: grow the heap at the end of the data segment ----
    sys_brk 0                           ; query: rax = current break
    mov r14, rax                        ; r14 = start of our new heap
    lea r15, [rax + HEAP_STEP]          ; r15 = the break we want
    sys_brk r15                         ; ask for HEAP_STEP more bytes
    cmp rax, r15                        ; brk returns the new break,
    jb .brk_failed                      ;   or the old one on failure
    mov byte [r14], 'o'
    mov byte [r14 + 1], 'k'
    print_lit "brk: grew the heap by "
    print_udec HEAP_STEP
    print_lit " bytes, wrote "
    sys_write STDOUT, r14, 2
    print_nl
    sys_brk r14                         ; shrink back
    sys_exit 0

.brk_failed:
    fail "brk: no memory"
```

```sh
tools/nkbuild memory.asm && build/memory
```
```text
bss: last entry = 42
mmap: sum of 0..1048575 = 549755289600
brk: grew the heap by 4096 bytes, wrote ok
```

## Step by step

### 1. `.bss` for fixed sizes
`table: resq TABLE_LEN` reserves 8000 bytes that are zero when the program starts. `.bss` takes no space in the executable file; the kernel provides zeroed pages on first touch, so even a large `.bss` array costs only what is used. [[Example - paint]] keeps 4.8 MB of points this way. Limits: the size is fixed at assembly time, and the memory is never returned. See [[Sections and Data]].

### 2. `alloc_pages` / `mmap` for run-time sizes
[[alloc_pages]] `LEN` is [[sys_mmap]] `0, LEN, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0`: ask the kernel for `LEN` bytes of new, private, zero-filled memory not backed by a file. It returns the address in `rax`, or `-errno` (usually `-ENOMEM`), so check it with [[or_die]] or [[jerr]].
- The kernel works in 4096-byte pages; `LEN` is rounded up. Asking for 10 bytes uses a whole page, so `mmap` suits large blocks, not many small ones.
- The address is page-aligned, which is more than enough for any SSE/AVX alignment.
- Return the memory with [[sys_munmap]] `ADDR, LEN`, using the same length.
- Accessing past the end gives a segmentation fault (or silently uses the rest of the last page).

Constants: [[Memory Constants]].

### 3. `brk` for a heap you manage
The *program break* is the end of the data segment. [[sys_brk]] `0` returns the current break; [[sys_brk]] `ADDR` moves it, and memory between the old and new break becomes usable. The raw syscall returns the new break on success and the **old** break on failure (not `-errno`), so compare the result with the address you asked for. Moving it back releases the memory.

`brk` gives one contiguous region, which makes it a base for a simple bump allocator: keep a "next free" pointer, hand out blocks by advancing it, and grow the break when it passes the end. Do not use `brk` in a `main` program: libc's `malloc` owns the break there. (The kit's heap does not use `brk`, only `mmap`, so the two do not get in each other's way.)

## Growing a buffer with `mremap`

[[sys_mremap]] resizes a mapping, moving it if necessary (and copying the contents).

```nasm
; grow.asm - a buffer that doubles in size with mremap
%include "io.inc"

section .text
global _start
_start:
    mov r13, 4096                       ; r13 = capacity in bytes
    alloc_pages r13
    or_die "alloc_pages"
    mov r12, rax                        ; r12 = buffer
    xor ebx, ebx                        ; rbx = number of qwords stored
.push:
    lea rax, [rbx*8 + 8]
    cmp rax, r13
    jbe .store                          ; still room
    lea r14, [r13*2]                    ; double the capacity
    sys_mremap r12, r13, r14, MREMAP_MAYMOVE        ; may move: use the new address
    or_die "mremap"
    mov r12, rax
    mov r13, r14
.store:
    mov [r12 + rbx*8], rbx
    inc rbx
    cmp rbx, 100000
    jb .push

    print_lit "stored "
    print_udec rbx
    print_lit " qwords, capacity "
    print_udec r13
    print_lit " bytes, last = "
    print_udec qword [r12 + 8*99999]
    print_nl
    sys_munmap r12, r13
    sys_exit 0
```
```text
stored 100000 qwords, capacity 1048576 bytes, last = 99999
```

With `MREMAP_MAYMOVE` the block can move to a new address, so every pointer into it must be recomputed from the new base (`r12`). Doubling the capacity keeps the number of `mremap` calls small (8 here for 100 000 entries). [[read_file]] grows its buffer the same way.

## Variations

- **libc's allocator:** in a `main` program, `extern malloc, free, realloc` and `ccall malloc, size` (pointer or 0 in `rax`), `ccall free, ptr`. `malloc` returns 16-byte-aligned blocks and is fast for small objects. Never free a `malloc` block with [[mem_free]] or the other way round. [[Recipe - Call Any C Function]].
- **Memory on the stack:** `sub rsp, N` reserves `N` bytes, freed by `add rsp, N` (or by `mov rsp, rbp` in a [[cfunc]]). Keep `rsp` 16-byte aligned before C calls (`N` a multiple of 16), and remember that nasmkit macros do not accept `rsp`-relative arguments: take the address first with `mov rbx, rsp` or `lea rbx, [rsp + 8]` ([[How Macro Arguments Are Passed]]).
- **Guard pages:** map one extra page and make it inaccessible with [[sys_mprotect]] (`PROT_NONE`): overruns then crash at once instead of corrupting data.
- **Memory shared with a child:** use `MAP_SHARED|MAP_ANONYMOUS` instead of `MAP_PRIVATE` before `fork`; both processes then see each other's writes.
- **A file in memory:** `sys_mmap 0, size, PROT_READ, MAP_PRIVATE, fd, 0` maps a file's contents directly; or use [[read_file]].

## See also
- [[heap.inc]]: [[mem_alloc]], [[mem_alloc_zero]], [[mem_realloc]], [[mem_free]], [[mem_size]]
- [[Recipe - Dynamic Arrays]], [[Recipe - Build Output in a Buffer]]
- [[alloc_pages]], [[sys_mmap]], [[sys_munmap]], [[sys_mremap]], [[sys_brk]]
- [[Memory Constants]]
- [[Sections and Data]]
- [[Error Handling]]
