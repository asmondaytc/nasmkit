---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_mprotect

Change the access rights (read, write, execute) of pages you have mapped. Use it for guard pages, read-only tables, or code you generate at run time.

**Syscall:** number 10 (`SYS_mprotect`) · `man 2 mprotect` · `int mprotect(void *addr, size_t len, int prot);`

## Syntax
```nasm
sys_mprotect ADDR, LEN, PROT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | start of the range; **must be page aligned** (a multiple of 4096) | register, label |
| `LEN` | length in bytes; rounded up to whole pages | register, immediate |
| `PROT` | new rights: `PROT_NONE` (0) or an OR of `PROT_READ` (1), `PROT_WRITE` (2), `PROT_EXEC` (4) | immediate, register |

## Result
- `rax` = 0 on success.
- `rax` = `-EINVAL` (22) if `ADDR` is not page aligned or `PROT` has unknown bits, `-ENOMEM` (12) if part of the range is not mapped, `-EACCES` (13) if a file mapping does not allow the rights asked for. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Make a page read-only, then writable again:

```nasm
%include "io.inc"

section .text
global _start
_start:
    alloc_pages 4096
    or_die "mmap"
    mov rbx, rax
    mov byte [rbx], 65              ; still writable
    sys_mprotect rbx, 4096, PROT_READ
    mov r15, rax                    ; save: print_lit overwrites rax
    print_lit "mprotect PROT_READ: "
    print_sdec r15
    print_nl
    movzx r15d, byte [rbx]          ; reading is still allowed
    print_lit "byte 0 = "
    print_udec r15
    print_nl
    ; mov byte [rbx], 66 here would now crash with SIGSEGV
    sys_mprotect rbx, 4096, PROT_READ | PROT_WRITE
    mov byte [rbx], 66              ; writable again
    lea rcx, [rbx + 1]
    sys_mprotect rcx, 4096, PROT_READ   ; not page aligned
    mov r15, rax
    print_lit "misaligned: "
    print_sdec r15
    print_lit "  (-EINVAL)", 10
    sys_exit 0
```
```text
mprotect PROT_READ: 0
byte 0 = 65
misaligned: -22  (-EINVAL)
```

## Notes
- **An access the rights forbid crashes** with `SIGSEGV`, exactly as on unmapped memory. A `PROT_NONE` page at the end of a buffer turns an overrun into an immediate crash instead of silent corruption.
- **Whole pages only.** Rights belong to pages, not bytes: keep data that needs different rights on different pages.
- **Writable and executable at once** (`PROT_WRITE | PROT_EXEC`) is refused on some hardened systems. Write the code first, then switch the page to `PROT_READ | PROT_EXEC`.
- [[alloc_pages]] and [[sys_mmap]] return page-aligned addresses, so their results can be passed straight in.

## Under the hood
```nasm
    ; sys_mprotect rbx, 4096, PROT_READ  expands to:
    sys SYS_mprotect, rbx, 4096, 1
```

## See also
- [[sys_mmap]], [[sys_munmap]], [[alloc_pages]]
- [[sys_madvise]], [[sys_mincore]]
- [[Memory Constants]]
