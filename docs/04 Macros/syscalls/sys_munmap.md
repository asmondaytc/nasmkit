---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_munmap

Remove a memory mapping made with [[sys_mmap]] or [[alloc_pages]], returning the memory to the system.

**Syscall:** number 11 (`SYS_munmap`) · `man 2 munmap` · `int munmap(void *addr, size_t length);`

## Syntax
```nasm
sys_munmap ADDR, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | start of the range; **must be page aligned** (a multiple of 4096) | register, label |
| `LEN` | length in bytes; rounded up to whole pages | register, immediate, `qword [mem]` |

## Result
- `rax` = 0 on success, including when the range was not mapped.
- `rax` = `-EINVAL` (22) if `ADDR` is not page aligned or `LEN` is 0. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

%define LEN (1024*1024)

section .text
global _start
_start:
    alloc_pages LEN
    or_die "mmap"
    mov rbx, rax
    mov byte [rbx + LEN - 1], 1     ; touch the last byte
    sys_munmap rbx, LEN
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "munmap returned "
    print_sdec r15
    print_nl
    sys_munmap rbx, 100             ; unmapping again is not an error
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "again: "
    print_sdec r15
    print_nl
    sys_munmap 1, 4096              ; address not page aligned
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "misaligned: "
    print_sdec r15
    print_lit "  (-EINVAL)", 10
    sys_exit 0
```
```text
munmap returned 0
again: 0
misaligned: -22  (-EINVAL)
```

## Notes
- **Use the address mmap returned and the same length.** You can also unmap part of a mapping; whole pages are removed.
- **Unmapping an unmapped range is not an error**, so a double free goes unnoticed here.
- **Any later access to the range crashes** with a segmentation fault (`SIGSEGV`). Clear pointers you keep in memory after unmapping.
- Memory is released automatically when the program exits; short programs often skip `munmap`.
- Buffers from [[read_file]] are freed with [[free_file]], which calls munmap for you.

## Under the hood
```nasm
    ; sys_munmap rbx, LEN  expands to:
    sys SYS_munmap, rbx, 1048576
```

## See also
- [[sys_mmap]], [[alloc_pages]]
- [[free_file]]
- [[Recipe - Allocate Memory]]
