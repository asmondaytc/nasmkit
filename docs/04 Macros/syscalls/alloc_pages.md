---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# alloc_pages

Allocate a block of zero-filled, readable and writable memory. A shortcut for an anonymous private [[sys_mmap]].

**Syscall:** number 9 (`SYS_mmap`) · `man 2 mmap` · `mmap(NULL, len, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0)`

## Syntax
```nasm
alloc_pages LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `LEN` | number of bytes; rounded up to a multiple of 4096 | register, immediate (below 2 GiB), `equ` constant, `qword [mem]` |

## Result
- `rax` = address of the new memory, page aligned, all bytes zero.
- `rax` = `-errno` on failure: `-ENOMEM` (12, not enough memory), `-EINVAL` (22, `LEN` is 0). Check with [[or_die]] or [[jerr]]. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8, r9
- **Preserves:** everything else

## Example
Allocate an 8 MB array of a million qwords, fill it and sum it:

```nasm
%include "io.inc"

%define COUNT 1000000            ; one million qwords = 8 MB

section .text
global _start
_start:
    alloc_pages COUNT*8
    or_die "alloc_pages"
    mov rbx, rax                ; rbx = array of COUNT qwords, all zero

    xor ecx, ecx                ; fill a[i] = i
.fill:
    mov [rbx + rcx*8], rcx
    inc rcx
    cmp rcx, COUNT
    jb .fill

    xor eax, eax                ; sum them
    xor ecx, ecx
.sum:
    add rax, [rbx + rcx*8]
    inc rcx
    cmp rcx, COUNT
    jb .sum

    mov r12, rax                ; save: print_lit overwrites rax
    print_lit "sum = "
    print_udec r12
    print_nl
    sys_munmap rbx, COUNT*8
    sys_exit 0
```
```text
sum = 499999500000
```

## Notes
- **Free it with [[sys_munmap]]** using the same length, or let program exit free it.
- **Small allocations waste memory:** every call takes at least one 4 KiB page. For many small objects, allocate one large block and divide it yourself.
- The memory is committed lazily: an untouched gigabyte costs almost nothing until written.
- The address is page aligned, so it is also aligned for SSE (16 bytes) and AVX (32 bytes) loads.
- **Save the result before printing**: [[print_lit]] and the other output macros overwrite `rax`, as they would the sum in the example.
- Clobbers six argument registers, including r8–r10. Keep values you need in rbx, rbp or r12–r15.

## Under the hood
```nasm
    ; alloc_pages LEN  expands to:
    sys_mmap 0, LEN, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0
```

## See also
- [[sys_mmap]]: full control (file mappings, shared memory)
- [[sys_munmap]]
- [[sys_brk]]
- [[Memory Constants]]
- [[Recipe - Allocate Memory]]
