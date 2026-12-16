---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_writev

Write several buffers with one call (gather output), as if they were one contiguous block.

**Syscall:** number 20 (`SYS_writev`) · `man 2 writev` · `ssize_t writev(int fd, const struct iovec *iov, int iovcnt);`

## Syntax
```nasm
sys_writev FD, IOV, IOVCNT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open descriptor | register, immediate (`STDOUT`), `qword [mem]` |
| `IOV` | address of an array of `struct iovec` | label, register |
| `IOVCNT` | number of entries (at most 1024) | register, immediate |

### struct iovec (16 bytes, `IOVEC_SIZE`)
| Offset | Size | Field |
|---|---|---|
| 0 | 8 | `iov_base`: address of the buffer |
| 8 | 8 | `iov_len`: its length in bytes |

Entry `i` of an array is at `iov + i * IOVEC_SIZE`.

## Result
- `rax` = the total number of bytes written.
- `rax` = `-errno` as for [[sys_write]] (`-EBADF`, `-EPIPE`, `-EAGAIN`…), plus `-EINVAL` (22) for a bad `IOVCNT`. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Print a greeting from three separate pieces in one system call:

```nasm
%include "io.inc"

section .data
hello: db "Hello, "
name:  db "world"
bang:  db "!", 10
iov:                                ; struct iovec[3]: base, len
    dq hello, 7
    dq name,  5
    dq bang,  2

section .text
global _start
_start:
    sys_writev STDOUT, iov, 3       ; one call, three pieces
    or_die "writev"
    mov rbx, rax
    print_lit "writev wrote "
    print_udec rbx
    print_lit " bytes", 10
    sys_exit 0
```
```text
Hello, world!
writev wrote 14 bytes
```

## Notes
- **One write, not three:** the pieces go out as a single write, so you save system calls, and on a pipe (up to 4096 bytes in total) or an `O_APPEND` file another writer's output cannot land between them.
- It can write less than the total on a pipe or socket that is full; then the rest has to be sent with adjusted entries.
- A typical use: a header built at run time plus a constant body, without copying both into one buffer.

## Under the hood
```nasm
    ; sys_writev STDOUT, iov, 3  expands to:
    sys SYS_writev, 1, iov, 3
```

## See also
- [[sys_readv]]
- [[sys_write]], [[sys_pwrite]]
- [[File and IO Constants]]
