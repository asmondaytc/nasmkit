---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getsockopt

Read the current value of a socket option, or a socket's pending error.

**Syscall:** number 55 (`SYS_getsockopt`) · `man 2 getsockopt`, `man 7 socket` · `int getsockopt(int sockfd, int level, int optname, void *optval, socklen_t *optlen);`

## Syntax
```nasm
sys_getsockopt FD, LEVEL, OPTION, VALUE, LENPTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | socket | register, `qword [mem]` |
| `LEVEL` | `SOL_SOCKET` (1), `IPPROTO_TCP` (6), … | immediate |
| `OPTION` | option to read; the options are listed in [[sys_setsockopt#Common options]] | immediate |
| `VALUE` | address of a buffer for the value | label, register |
| `LENPTR` | **address** of a 32-bit int: in = size of `VALUE`, out = bytes stored | label, register |

Read-only options worth knowing: `SO_ERROR` (4) returns and clears the socket's pending error (positive errno, 0 if none); `SO_TYPE` (3) returns `SOCK_STREAM` or `SOCK_DGRAM`.

## Result
- `rax` = 0; `VALUE` filled and `[LENPTR]` set to its size.
- `rax` = `-errno`: `-ENOPROTOOPT` (92), `-EFAULT` (14, `LENPTR` is a number instead of an address), `-EINVAL` (22), `-EBADF` (9), `-ENOTSOCK` (88). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

%define SO_RCVBUF 8

section .data
val:    dd 0                    ; option value (an int)
vallen: dd 4                    ; in/out length for getsockopt
want:   dd 32768

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov rbx, rax

    sys_getsockopt rbx, SOL_SOCKET, SO_RCVBUF, val, vallen
    or_die "getsockopt"
    print_lit "default SO_RCVBUF: "
    mov eax, [val]
    print_udec rax
    print_nl

    sys_setsockopt rbx, SOL_SOCKET, SO_RCVBUF, want, 4
    or_die "setsockopt"
    mov dword [vallen], 4
    sys_getsockopt rbx, SOL_SOCKET, SO_RCVBUF, val, vallen
    or_die "getsockopt"
    print_lit "after asking for 32768: "
    mov eax, [val]
    print_udec rax
    print_lit "  (the kernel doubles it)", 10
    sys_exit 0
```
```text
default SO_RCVBUF: 131072
after asking for 32768: 65536  (the kernel doubles it)
```

## Notes
- **The fifth argument is a pointer** to the length, unlike [[sys_setsockopt]] where it is the length itself. `sys_getsockopt fd, SOL_SOCKET, SO_RCVBUF, val, 4` fails with `-EFAULT`.
- **Reset the length before each call** (`mov dword [vallen], 4`): the kernel overwrites it.
- **After a non-blocking [[sys_connect]]** returns `-EINPROGRESS` and [[sys_poll]] reports `POLLOUT`, read `SO_ERROR`: 0 means connected, otherwise it is the (positive) errno of the failure.

## Under the hood
```nasm
    ; sys_getsockopt rbx, SOL_SOCKET, SO_RCVBUF, val, vallen  expands to:
    sys SYS_getsockopt, rbx, 1, 8, val, vallen
```

## See also
- [[sys_setsockopt]]
- [[sys_connect]], [[sys_socket]]
- [[Socket Constants]]
