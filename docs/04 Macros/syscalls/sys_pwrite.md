---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_pwrite

Write to a given offset in a file without moving the file position: patch bytes in place.

**Syscall:** number 18 (`SYS_pwrite64`) · `man 2 pwrite` · `ssize_t pwrite(int fd, const void *buf, size_t count, off_t offset);`

## Syntax
```nasm
sys_pwrite FD, BUF, COUNT, OFFSET
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a descriptor of a regular file opened for writing | register, immediate, `qword [mem]` |
| `BUF` | the bytes to write | label, register, `"string"` |
| `COUNT` | number of bytes | register, immediate |
| `OFFSET` | byte position in the file to write at | register, immediate |

## Result
- `rax` = the number of bytes written.
- `rax` = `-errno`: `-ESPIPE` (29) on a pipe or socket, `-EBADF` (9, not open for writing), `-ENOSPC` (28), `-EINVAL` (22, negative offset). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Patch one byte of a file, then write past its end:

```nasm
%include "io.inc"

cstr path, "/tmp/nk_pwrite_demo.txt"

section .bss
buf: resb 32

section .text
global _start
_start:
    sys_open path, O_RDWR | O_CREAT | O_TRUNC, 0600o
    or_die "open"
    mov rbx, rax
    sys_write rbx, "hello world", 11
    sys_pwrite rbx, "W", 1, 6       ; patch offset 6 in place
    or_die "pwrite"
    sys_pwrite rbx, "!", 1, 14      ; past the end: bytes 11-13 become 0
    sys_pread rbx, buf, 32, 0
    mov r12, rax
    print_lit "file is "
    print_udec r12
    print_lit " bytes: "
    sys_write STDOUT, buf, 11
    print_nl
    movzx r15d, byte [buf + 12]
    print_lit "byte 12 = "
    print_udec r15
    print_nl
    sys_close rbx
    sys_unlink path
    sys_exit 0
```
```text
file is 15 bytes: hello World
byte 12 = 0
```

## Notes
- **The file position is not used and not changed**, so a following [[sys_write]] continues where it was.
- **Writing past the end** extends the file; the gap reads as zero bytes.
- **`O_APPEND` wins:** on a descriptor opened with `O_APPEND`, Linux appends the data at the end whatever `OFFSET` says.
- A string literal works as `BUF`, as with [[sys_write]]; its length you still give yourself.

## Under the hood
```nasm
    ; sys_pwrite rbx, "W", 1, 6  expands to:
    sys SYS_pwrite64, rbx, "W", 1, 6     ; the string goes to .rodata
```

## See also
- [[sys_pread]]
- [[sys_write]], [[sys_lseek]]
- [[sys_ftruncate]]
