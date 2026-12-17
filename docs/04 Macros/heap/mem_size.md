---
tags: [macro, layer/heap]
layer: "[[heap.inc]]"
---
# mem_size

How many bytes a block from [[mem_alloc]] really holds: the request rounded up to its size class or to whole pages.

## Syntax
```nasm
mem_size PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | a live block from [[mem_alloc]] | register, `qword [mem]` |

## Result
- `rax` = usable bytes (always ≥ what was requested). A bad or freed `PTR` stops the program, as in [[mem_free]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mem_size.asm - what you ask for vs what you get
%include "heap.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov rbx, 1
.loop:
    mem_alloc rbx
    mov r12, rax
    mem_size r12
    print "asked %5d  usable %5d\n", rbx, rax
    mem_free r12
    imul rbx, rbx, 7
    cmp rbx, 20000
    jb .loop
    sys_exit 0
```
```text
$ ./build/mem_size
asked     1  usable    16
asked     7  usable    16
asked    49  usable    64
asked   343  usable   512
asked  2401  usable  4080
asked 16807  usable 20464
```

## Notes
- Up to 2048 bytes the classes are powers of two from 16; above that the block is page-rounded minus its 16-byte header (2401 → 4080, 16807 → 20464).
- With `NK_HEAP_DEBUG=1` every block's capacity is its size rounded up to 16 (at least 16), so that its end touches the guard page: 100 → 112, 2401 → 2416.
- Code that grows a buffer can use the slack: if the new size is ≤ `mem_size`, [[mem_realloc]] returns the same block without copying.

## See also
- [[mem_alloc]], [[mem_realloc]], [[heap.inc]]
