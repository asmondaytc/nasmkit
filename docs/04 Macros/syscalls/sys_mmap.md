---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_mmap

Map memory into the program's address space: fresh zero-filled memory (anonymous mapping) or the contents of a file. This is the main way to get large blocks of memory without libc.

**Syscall:** number 9 (`SYS_mmap`) · `man 2 mmap` · `void *mmap(void *addr, size_t length, int prot, int flags, int fd, off_t offset);`

## Syntax
```nasm
sys_mmap ADDR, LEN, PROT, FLAGS, FD, OFFSET
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | address hint; pass 0 and let the kernel choose | immediate 0, register |
| `LEN` | length in bytes; rounded up to a multiple of the page size (4096) | register, immediate (below 2 GiB), `qword [mem]` |
| `PROT` | access: `PROT_READ`, `PROT_WRITE`, `PROT_EXEC` ORed, or `PROT_NONE` | immediate expression |
| `FLAGS` | `MAP_PRIVATE` or `MAP_SHARED`, plus `MAP_ANONYMOUS` for memory not backed by a file | immediate expression |
| `FD` | file to map, or -1 with `MAP_ANONYMOUS` | register, immediate |
| `OFFSET` | where in the file to start; **must be a multiple of 4096** | register, immediate |

Constants: [[Memory Constants]].

## Result
- `rax` = the start address of the mapping, page aligned.
- `rax` = `-errno` on failure: `-ENOMEM` (12, no memory or address space), `-EINVAL` (22, `LEN` is 0, `OFFSET` not page aligned, or neither `MAP_PRIVATE` nor `MAP_SHARED`), `-EACCES` (13, `FD` not opened for reading, or `PROT_WRITE` with `MAP_SHARED` on a read-only descriptor), `-EBADF` (9), `-ENODEV` (19, the file type cannot be mapped, such as a pipe). See [[Error Handling]].

**Check the result with [[jerr]] or [[or_die]].** Success gives an address, failure gives a value in -4095..-1, which is what `jerr` tests for. Do not compare with 0: the raw syscall never returns 0 (NULL) on failure, and C's `MAP_FAILED` (-1) is a libc convention that does not apply here.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8, r9
- **Preserves:** everything else

## Example
Print a file by mapping it into memory (open, [[sys_fstat]] for the size, map, write):

```nasm
%include "io.inc"

section .bss
st: resb Stat_size

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]             ; argv[1]
    sys_open rbx, O_RDONLY
    or_die "open"
    mov r12, rax                    ; r12 = fd
    sys_fstat r12, st
    or_die "fstat"
    mov r13, [st + Stat.st_size]         ; r13 = size
    test r13, r13
    jz .done                        ; mmap of length 0 fails: nothing to do

    sys_mmap 0, r13, PROT_READ, MAP_PRIVATE, r12, 0
    or_die "mmap"
    mov r14, rax                    ; r14 = address of the file's bytes
    sys_close r12                   ; the mapping stays valid after close

    sys_write STDOUT, r14, r13      ; print the whole file
    sys_munmap r14, r13
.done:
    sys_exit 0
.usage:
    fail "usage: sys_mmap FILE"
```
```sh
./build/sys_mmap sys_exit.asm
```
```text
%include "io.inc"

section .text
global _start
_start:
    print_lit "exiting with status 3", 10
    sys_exit 3
```

## Notes
- **For plain memory use [[alloc_pages]]**, which fills in the anonymous-mapping arguments for you.
- **Anonymous memory is zeroed** and is only really allocated when first touched.
- **`MAP_PRIVATE` vs `MAP_SHARED`:** with `MAP_PRIVATE`, writes to a file mapping stay in your process (copy-on-write). With `MAP_SHARED`, writes go to the file and are visible to other processes mapping it; this is also how two processes share memory after [[sys_fork]].
- **A length of 0 fails** with `-EINVAL`: an empty file cannot be mapped. Check the size first, as the example does.
- **The mapping outlives the descriptor:** you can [[sys_close]] the file right after mapping it.
- **Touching a file mapping past the end of the file** raises `SIGBUS` once you go past the last page.
- Release the memory with [[sys_munmap]], passing the same length.
- `LEN` of 2 GiB or more must be in a register: immediates are signed 32-bit.
- The six arguments use r10, r8 and r9 as well; the macro handles the order.

## Under the hood
```nasm
    ; sys_mmap 0, r13, PROT_READ, MAP_PRIVATE, r12, 0  expands to:
    sys SYS_mmap, 0, r13, 1, 2, r12, 0
    ; -> rdi=0, rsi=r13, rdx=1, r10=2, r8=r12, r9=0, eax=9, syscall
```

## See also
- [[alloc_pages]]: anonymous memory in one line
- [[sys_munmap]]: release a mapping
- [[sys_brk]]: the older heap interface
- [[sys_fstat]]: the file size to map
- [[read_file]]: read a whole file into memory
- [[Memory Constants]]
- [[Recipe - Allocate Memory]]
