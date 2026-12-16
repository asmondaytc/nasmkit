---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_madvise

Tell the kernel how you will use a range of mapped memory, or that you no longer need its contents.

**Syscall:** number 28 (`SYS_madvise`) · `man 2 madvise` · `int madvise(void *addr, size_t length, int advice);`

## Syntax
```nasm
sys_madvise ADDR, LEN, ADVICE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | start of the range; **must be page aligned** | register, label |
| `LEN` | length in bytes; rounded up to whole pages | register, immediate |
| `ADVICE` | one of the `MADV_*` values below | immediate |

### Advice values
| Name | Value | Meaning |
|---|---|---|
| `MADV_NORMAL` | 0 | no special treatment (the default) |
| `MADV_RANDOM` | 1 | expect random access: read ahead less |
| `MADV_SEQUENTIAL` | 2 | expect sequential access: read ahead more, drop pages behind |
| `MADV_WILLNEED` | 3 | expect access soon: start reading it in now |
| `MADV_DONTNEED` | 4 | the contents are not needed: free the pages now |

## Result
- `rax` = 0 on success.
- `rax` = `-EINVAL` (22) for an unaligned `ADDR` or an unknown `ADVICE`, `-ENOMEM` (12) if the range is not mapped. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Free one page of a buffer with `MADV_DONTNEED` while keeping the mapping:

```nasm
%include "io.inc"

section .text
global _start
_start:
    alloc_pages 8192
    or_die "mmap"
    mov rbx, rax
    mov byte [rbx], 42
    mov byte [rbx + 4096], 43
    sys_madvise rbx, 8192, MADV_SEQUENTIAL  ; a hint: changes no data
    mov r15, rax
    print_lit "MADV_SEQUENTIAL: "
    print_sdec r15
    print_nl
    sys_madvise rbx, 4096, MADV_DONTNEED    ; drop the first page only
    mov r15, rax
    print_lit "MADV_DONTNEED: "
    print_sdec r15
    print_nl
    movzx r15d, byte [rbx]
    movzx r14d, byte [rbx + 4096]
    print_lit "page 0 byte = "
    print_udec r15
    print_lit ", page 1 byte = "
    print_udec r14
    print_nl
    sys_exit 0
```
```text
MADV_SEQUENTIAL: 0
MADV_DONTNEED: 0
page 0 byte = 0, page 1 byte = 43
```

## Notes
- **`MADV_DONTNEED` is not just a hint.** On private anonymous memory the pages are freed at once and read back as zeros: the data is gone, but the addresses stay valid, so there is no need to map them again. An allocator can give memory back this way without unmapping it.
- The other values are hints: the kernel may ignore them, and they never change your data.
- On a shared or file mapping, `MADV_DONTNEED` drops only this process's copy; the next access reads the file again.

## Under the hood
```nasm
    ; sys_madvise rbx, 4096, MADV_DONTNEED  expands to:
    sys SYS_madvise, rbx, 4096, 4
```

## See also
- [[sys_mmap]], [[sys_munmap]], [[alloc_pages]]
- [[sys_mincore]]: which pages are in memory
- [[sys_mprotect]]
- [[Memory Constants]]
