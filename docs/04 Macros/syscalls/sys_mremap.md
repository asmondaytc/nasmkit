---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_mremap

Grow or shrink a memory mapping, moving it to a new address if needed. The contents are kept, without copying them yourself.

**Syscall:** number 25 (`SYS_mremap`) · `man 2 mremap` · `void *mremap(void *old_address, size_t old_size, size_t new_size, int flags, ... /* void *new_address */);`

## Syntax
```nasm
sys_mremap OLD, OLD_LEN, NEW_LEN, FLAGS [, NEW_ADDR]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `OLD` | start of the existing mapping; page aligned | register |
| `OLD_LEN` | its current length | register, immediate |
| `NEW_LEN` | the length you want | register, immediate |
| `FLAGS` | `MREMAP_MAYMOVE` (1): the kernel may move the block; 0: resize in place or fail | immediate |
| `NEW_ADDR` | only with `MREMAP_FIXED` (2, not defined in `syscalls.inc`); default 0 | register, immediate |

## Result
- `rax` = the (possibly new) address of the mapping.
- `rax` = `-ENOMEM` (12) if it cannot grow in place and `MREMAP_MAYMOVE` was not given, `-EINVAL` (22) for an unaligned `OLD` or bad flags, `-EFAULT` (14) if `OLD` is not mapped. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8
- **Preserves:** everything else

## Example
Grow a one-page block to 1 MiB and shrink it again:

```nasm
%include "io.inc"

%define OLD 4096
%define NEW (1024 * 1024)

section .text
global _start
_start:
    alloc_pages OLD
    or_die "mmap"
    mov rbx, rax
    mov qword [rbx], 12345          ; some data in the old block
    sys_mremap rbx, OLD, NEW, MREMAP_MAYMOVE
    or_die "mremap"
    mov rbx, rax                    ; the block may have moved: use the new address
    mov byte [rbx + NEW - 1], 1     ; the whole new size is usable
    print_lit "first qword after growing: "
    print_udec qword [rbx]
    print_nl
    sys_mremap rbx, NEW, OLD, 0     ; shrinking never moves
    mov r15, rax
    sub r15, rbx
    print_lit "shrunk in place, address change: "
    print_sdec r15
    print_nl
    sys_munmap rbx, OLD
    sys_exit 0
```
```text
first qword after growing: 12345
shrunk in place, address change: 0
```

## Notes
- **Always use the returned address.** With `MREMAP_MAYMOVE` the block can move; every pointer into it must be recomputed from the new start. The old addresses become invalid.
- Growing is cheap: no bytes are copied, the kernel moves page table entries. Doubling the size each time keeps the number of calls small, as [[read_file]] and [[mem_realloc]] do.
- Shrinking never moves the block; the pages past the new end are released.
- The new part of an anonymous mapping reads as zeros.

## Under the hood
```nasm
    ; sys_mremap rbx, 4096, 1048576, MREMAP_MAYMOVE  expands to:
    sys SYS_mremap, rbx, 4096, 1048576, 1, 0
```

## See also
- [[sys_mmap]], [[sys_munmap]], [[alloc_pages]]
- [[mem_realloc]], [[read_file]]
- [[Recipe - Allocate Memory]]
- [[Memory Constants]]
