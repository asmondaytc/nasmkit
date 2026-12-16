---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_socket

Create a network socket and get a file descriptor for it. The first step of every TCP or UDP program.

**Syscall:** number 41 (`SYS_socket`) · `man 2 socket`, `man 7 ip`, `man 7 tcp` · `int socket(int domain, int type, int protocol);`

## Syntax
```nasm
sys_socket DOMAIN, TYPE, PROTOCOL
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DOMAIN` | address family: `AF_INET` (2) IPv4, `AF_UNIX` (1) local sockets; `AF_INET6` is 10 (not defined in `syscalls.inc`) | immediate |
| `TYPE` | `SOCK_STREAM` (1) a connection: TCP; `SOCK_DGRAM` (2) separate messages: UDP. May be ORed with `O_NONBLOCK` (`SOCK_NONBLOCK`) and `O_CLOEXEC` (`SOCK_CLOEXEC`) | immediate expression |
| `PROTOCOL` | 0 = the default for the type (TCP for stream, UDP for datagram) | immediate 0 |

Constants: [[Socket Constants]].

## Result
- `rax` = the new socket descriptor.
- `rax` = `-errno`: `-EAFNOSUPPORT` (97, unknown address family), `-EINVAL` (22, unknown type), `-EPROTONOSUPPORT` (93), `-EMFILE` (24), `-EACCES` (13, not allowed, for example raw sockets as a normal user). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_STREAM, 0      ; TCP
    or_die "socket"
    mov rbx, rax
    sys_socket AF_INET, SOCK_DGRAM, 0       ; UDP
    or_die "socket"
    mov r12, rax
    print_lit "TCP socket fd "
    print_udec rbx
    print_lit ", UDP socket fd "
    print_udec r12
    print_nl
    sys_socket 12345, SOCK_STREAM, 0        ; no such address family
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "bad domain: "
    print_sdec r15
    print_lit "  (-EAFNOSUPPORT)", 10
    sys_exit 0
```
```text
TCP socket fd 3, UDP socket fd 4
bad domain: -97  (-EAFNOSUPPORT)
```

## Notes
- A new socket is not connected to anything. Next steps: a **server** calls [[sys_setsockopt]] (`SO_REUSEADDR`), [[sys_bind]], [[sys_listen]], [[sys_accept]]; a **client** calls [[sys_connect]]. UDP programs use [[sys_bind]] and [[sys_sendto]] / [[sys_recvfrom]].
- The descriptor works with [[sys_read]], [[sys_write]], [[sys_poll]] and [[sys_close]] like any other.
- `SOCK_NONBLOCK` and `SOCK_CLOEXEC` have the same values as `O_NONBLOCK` (0x800) and `O_CLOEXEC` (0x80000), so `SOCK_STREAM|O_NONBLOCK` works.

## Under the hood
```nasm
    ; sys_socket AF_INET, SOCK_STREAM, 0  expands to:
    sys SYS_socket, 2, 1, 0
```

## See also
- [[sys_bind]], [[sys_listen]], [[sys_accept]], [[sys_connect]]
- [[sys_send]], [[sys_recv]], [[sys_sendto]], [[sys_recvfrom]]
- [[sys_setsockopt]]
- [[Socket Constants]]
- [[Recipe - TCP Server]], [[Example - echo_server]]
