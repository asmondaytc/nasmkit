---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_readv

Read into several buffers with one call (scatter input): the first buffer is filled, then the next, and so on.

**Syscall:** number 19 (`SYS_readv`) · `man 2 readv` · `ssize_t readv(int fd, const struct iovec *iov, int iovcnt);`

## Syntax
```nasm
sys_readv FD, IOV, IOVCNT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open descriptor | register, immediate, `qword [mem]` |
| `IOV` | address of an array of `struct iovec` | label, register |
| `IOVCNT` | number of entries in the array (at most 1024) | register, immediate |

### struct iovec (16 bytes, `IOVEC_SIZE`)
| Offset | Size | Field |
|---|---|---|
| 0 | 8 | `iov_base`: address of the buffer |
| 8 | 8 | `iov_len`: its length in bytes |

Entry `i` of an array is at `iov + i * IOVEC_SIZE`.

## Result
- `rax` = the total number of bytes read, over all buffers; 0 at end of file.
- `rax` = `-errno` as for [[sys_read]], plus `-EINVAL` (22) for a bad `IOVCNT` or a total length that overflows. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Split a message into a fixed 4-byte header and the rest:

```nasm
%include "io.inc"

section .bss
pfd:  resd 2
head: resb 4
body: resb 16
iov:  resq 4                        ; two struct iovec

section .text
global _start
_start:
    sys_pipe pfd
    or_die "pipe"
    mov r12d, [pfd]
    mov r13d, [pfd + 4]
    sys_write r13, "HEADpayload", 11
    lea rax, [head]                 ; iov[0] = head, 4 bytes
    mov [iov], rax
    mov qword [iov + 8], 4
    lea rax, [body]                 ; iov[1] = body, 16 bytes
    mov [iov + IOVEC_SIZE], rax
    mov qword [iov + IOVEC_SIZE + 8], 16
    sys_readv r12, iov, 2
    or_die "readv"
    mov rbx, rax
    print_lit "readv returned "
    print_udec rbx
    print_nl
    print_lit "head: "
    sys_write STDOUT, head, 4
    print_lit 10, "body: "
    sub rbx, 4                      ; what went into the second buffer
    sys_write STDOUT, body, rbx
    print_nl
    sys_exit 0
```
```text
readv returned 11
head: HEAD
body: payload
```

## Notes
- **Buffers are filled in order.** A short read fills the first buffers completely and stops part-way into a later one; work out from `rax` how much each got.
- One call is atomic with respect to other readers of the same descriptor, which separate [[sys_read]] calls are not.
- Fill in the array at run time with addresses (`lea`) or statically with `dq label, length` in `.data`.

## Under the hood
```nasm
    ; sys_readv r12, iov, 2  expands to:
    sys SYS_readv, r12, iov, 2
```

## See also
- [[sys_writev]]
- [[sys_read]], [[sys_pread]]
- [[File and IO Constants]]
