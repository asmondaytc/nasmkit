---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_setsockopt

Set an option on a socket: address reuse, buffer sizes, timeouts, TCP behaviour.

**Syscall:** number 54 (`SYS_setsockopt`) · `man 2 setsockopt`, `man 7 socket`, `man 7 tcp` · `int setsockopt(int sockfd, int level, int optname, const void *optval, socklen_t optlen);`

## Syntax
```nasm
sys_setsockopt FD, LEVEL, OPTION, VALUE, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | socket | register, `qword [mem]` |
| `LEVEL` | which layer the option belongs to: `SOL_SOCKET` (1) general; `IPPROTO_TCP` (6) TCP | immediate |
| `OPTION` | the option, see the table below | immediate |
| `VALUE` | **address** of the value, not the value itself | label, register |
| `LEN` | size of the value in bytes: 4 for an `int` | immediate |

### Common options
| Level | Option | Value | Effect |
|---|---|---|---|
| `SOL_SOCKET` | `SO_REUSEADDR` (2) | int 1 | allow [[sys_bind]] while old connections are in `TIME_WAIT` |
| `SOL_SOCKET` | `SO_KEEPALIVE` (9) | int 1 | detect dead TCP peers |
| `SOL_SOCKET` | `SO_RCVBUF` (8), `SO_SNDBUF` (7) | int bytes | buffer sizes (the kernel doubles the value) |
| `SOL_SOCKET` | `SO_RCVTIMEO` (20), `SO_SNDTIMEO` (21) | `struct timeval` (16 bytes) | timeouts: a blocked receive/send returns `-EAGAIN` |
| `IPPROTO_TCP` (6) | `TCP_NODELAY` (1) | int 1 | send small writes at once (no Nagle delay) |

Only `SOL_SOCKET` and `SO_REUSEADDR` are defined in `syscalls.inc`; define the others. See [[Socket Constants]].

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-ENOPROTOOPT` (92, unknown option for that level), `-EINVAL` (22, bad `LEN`), `-EFAULT` (14, `VALUE` is not an address), `-EBADF` (9), `-ENOTSOCK` (88). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8
- **Preserves:** everything else

## Example
Read the receive buffer size, set it, and read it back:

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
- **`VALUE` is a pointer.** `sys_setsockopt fd, SOL_SOCKET, SO_REUSEADDR, 1, 4` passes address 1 and fails with `-EFAULT`. Put the value in memory (`one: dd 1`) and pass its label.
- **The value is a 32-bit `int`** for almost every option: `dd`, with `LEN` 4.
- **Set `SO_REUSEADDR` before [[sys_bind]]**: afterwards it has no effect on that bind.
- `SO_RCVBUF`/`SO_SNDBUF` values are doubled by the kernel to allow for bookkeeping, and capped by `/proc/sys/net/core/rmem_max` and `wmem_max`.

## Under the hood
```nasm
    ; sys_setsockopt rbx, SOL_SOCKET, SO_REUSEADDR, one, 4  expands to:
    sys SYS_setsockopt, rbx, 1, 2, one, 4
```

## See also
- [[sys_getsockopt]]: read an option
- [[sys_bind]], [[sys_socket]]
- [[Socket Constants]]
- [[Recipe - TCP Server]], [[Example - echo_server]]
