---
tags: [constants]
source: include/syscalls.inc
---
# Memory Constants

Protection and mapping flags for [[sys_mmap]] and [[sys_mprotect]], and the flag and advice values of [[sys_mremap]] and [[sys_madvise]] (defined in [[syscalls.inc]]). [[alloc_pages]] uses `PROT_READ | PROT_WRITE` and `MAP_PRIVATE | MAP_ANONYMOUS`, which is what you want for plain working memory.

## Protection (PROT)
OR them together for the `PROT` argument.

| Name | Value | Meaning |
|---|---|---|
| `PROT_NONE` | 0 | no access (a guard page) |
| `PROT_READ` | 1 | pages can be read |
| `PROT_WRITE` | 2 | pages can be written |
| `PROT_EXEC` | 4 | pages can be executed |

## Mapping flags (MAP)
Choose exactly one of `MAP_SHARED` and `MAP_PRIVATE`, then OR in `MAP_ANONYMOUS` for memory not backed by a file.

| Name | Value | Meaning |
|---|---|---|
| `MAP_SHARED` | 0x01 | writes go to the file and are seen by other processes mapping it |
| `MAP_PRIVATE` | 0x02 | copy-on-write: writes stay private to this process |
| `MAP_ANONYMOUS` | 0x20 | no file: zero-filled memory; pass `FD` = -1 and `OFFSET` = 0 |

## mremap flags
| Name | Value | Meaning |
|---|---|---|
| `MREMAP_MAYMOVE` | 1 | [[sys_mremap]] may move the mapping to a new address if it cannot grow in place |

## madvise advice
One value for the `ADVICE` argument of [[sys_madvise]].

| Name | Value | Meaning |
|---|---|---|
| `MADV_NORMAL` | 0 | no special treatment |
| `MADV_RANDOM` | 1 | random access expected: little read-ahead |
| `MADV_SEQUENTIAL` | 2 | sequential access expected: aggressive read-ahead |
| `MADV_WILLNEED` | 3 | the range will be needed soon: read it in now |
| `MADV_DONTNEED` | 4 | free the pages now; private anonymous memory reads back as zeros |

## Example
```nasm
; k_mem.asm - map 1 MiB of anonymous memory, use it, unmap it
%include "io.inc"

%define SIZE (1024 * 1024)

section .text
global _start
_start:
    sys_mmap 0, SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    or_die "mmap"
    mov rbx, rax                        ; rbx = start of the block
    mov qword [rbx + SIZE - 8], 12345   ; last qword of the block
    print_lit "last qword: "
    print_udec qword [rbx + SIZE - 8]
    print_nl
    sys_munmap rbx, SIZE
    or_die "munmap"
    sys_exit 0
```
```text
last qword: 12345
```

## Notes
- Mappings are made in whole 4096-byte pages; the length is rounded up.
- `mmap` returns an address on success, `-errno` on failure: check with [[or_die]] or [[jerr]], which treat -4095…-1 as errors.
- `PROT_WRITE | PROT_EXEC` together is refused on some hardened systems. Map writable, fill, then change protection with [[sys_mprotect]].

## See also
- [[sys_mmap]], [[sys_munmap]], [[alloc_pages]], [[sys_brk]]
- [[sys_mprotect]], [[sys_mremap]], [[sys_madvise]], [[sys_mincore]]
- [[Recipe - Allocate Memory]]
- [[syscalls.inc]]
