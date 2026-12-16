---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_pread

Read from a given offset in a file without moving the file position. Several readers can share one descriptor this way.

**Syscall:** number 17 (`SYS_pread64`) · `man 2 pread` · `ssize_t pread(int fd, void *buf, size_t count, off_t offset);`

## Syntax
```nasm
sys_pread FD, BUF, COUNT, OFFSET
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open descriptor of a regular file (or block device) | register, immediate, `qword [mem]` |
| `BUF` | where to store the bytes | label, register |
| `COUNT` | maximum number of bytes to read | register, immediate |
| `OFFSET` | byte position in the file to read from | register, immediate |

## Result
- `rax` = the number of bytes read; fewer than `COUNT` near the end of the file, 0 at or past the end.
- `rax` = `-errno`: `-ESPIPE` (29) on a pipe, socket or terminal, `-EINVAL` (22) for a negative offset, `-EBADF` (9). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Read 5 bytes from the middle of a file while the position stays at its end:

```nasm
%include "io.inc"

cstr path, "/tmp/nk_pread_demo.txt"

section .bss
buf: resb 16

section .text
global _start
_start:
    sys_open path, O_RDWR | O_CREAT | O_TRUNC, 0600o
    or_die "open"
    mov rbx, rax
    sys_write rbx, "0123456789abcdef", 16   ; file position is now 16
    sys_pread rbx, buf, 5, 10       ; 5 bytes from offset 10
    or_die "pread"
    mov r12, rax
    print_lit "pread returned "
    print_udec r12
    print_lit ": "
    sys_write STDOUT, buf, r12
    print_nl
    sys_lseek rbx, 0, SEEK_CUR      ; pread did not move the position
    mov r15, rax
    print_lit "file position still "
    print_udec r15
    print_nl
    sys_pread rbx, buf, 16, 100     ; past the end of the file
    mov r15, rax
    print_lit "past the end: "
    print_sdec r15
    print_nl
    sys_close rbx
    sys_unlink path
    sys_exit 0
```
```text
pread returned 5: abcde
file position still 16
past the end: 0
```

## Notes
- **The file position is neither used nor changed.** Mixing `sys_pread` with [[sys_read]] on the same descriptor is safe; the reads do not disturb each other.
- **Only seekable files.** Pipes, sockets and terminals give `-ESPIPE`.
- The kernel's name is `pread64`; the macro is called `sys_pread` after the C function. The number is `SYS_pread64`.
- Like [[sys_read]], it may return fewer bytes than asked for; loop if you need them all.

## Under the hood
```nasm
    ; sys_pread rbx, buf, 5, 10  expands to:
    sys SYS_pread64, rbx, buf, 5, 10
```

## See also
- [[sys_pwrite]]
- [[sys_read]], [[sys_lseek]]
- [[sys_readv]]
