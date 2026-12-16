---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_bind

Give a socket a local address: the IP address and port it receives on. Servers bind to a known port before [[sys_listen]]; UDP receivers bind before [[sys_recvfrom]].

**Syscall:** number 49 (`SYS_bind`) · `man 2 bind`, `man 7 ip` · `int bind(int sockfd, const struct sockaddr *addr, socklen_t addrlen);`

## Syntax
```nasm
sys_bind FD, ADDR, ADDRLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | socket from [[sys_socket]] | register, `qword [mem]` |
| `ADDR` | address of a `struct sockaddr_in` (IPv4) | label, register |
| `ADDRLEN` | its size: 16 for `sockaddr_in` | immediate |

### struct sockaddr_in (16 bytes)
| Offset | Size | Field | Byte order | Example |
|---|---|---|---|---|
| 0 | 2 | `sin_family` | host (little-endian) | `dw AF_INET` |
| 2 | 2 | `sin_port` | **network (big-endian)** | `dw htons(8080)` |
| 4 | 4 | `sin_addr` | network | `dd INADDR_LOOPBACK` (127.0.0.1), `dd INADDR_ANY` (all interfaces) |
| 8 | 8 | `sin_zero` | padding, must be 0 | `dq 0` |

`htons(x)` is a `syscalls.inc` macro for constants: it swaps the two bytes of a 16-bit port at assembly time. For a port known only at run time, swap it yourself: `xchg al, ah` on a 16-bit value in `ax` (see [[Example - echo_server]]). `INADDR_LOOPBACK` is already stored in network order (`0x0100007F`). See [[Socket Constants]].

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EADDRINUSE` (98, the port is taken, or still in `TIME_WAIT` from a previous run), `-EACCES` (13, ports below 1024 need root), `-EADDRNOTAVAIL` (99, the IP is not one of this machine's addresses), `-EINVAL` (22, already bound, or bad `ADDRLEN`), `-EBADF` (9), `-ENOTSOCK` (88). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Bind a socket, then show that a second socket cannot take the same address:

```nasm
%include "io.inc"

%define PORT 47801

section .data
addr:                           ; struct sockaddr_in (16 bytes)
    dw AF_INET                  ;  +0 sin_family  (host order)
    dw htons(PORT)              ;  +2 sin_port    (network order!)
    dd INADDR_LOOPBACK          ;  +4 sin_addr    127.0.0.1
    dq 0                        ;  +8 sin_zero

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov rbx, rax
    sys_bind rbx, addr, 16
    or_die "bind"
    print_lit "bound to 127.0.0.1:47801", 10

    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov r12, rax
    sys_bind r12, addr, 16      ; same address, second socket
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "second bind: "
    print_sdec r15
    print_lit "  (-EADDRINUSE)", 10
    sys_exit 0
```
```text
bound to 127.0.0.1:47801
second bind: -98  (-EADDRINUSE)
```

## Notes
- **Forgetting `htons` is the classic bug.** `dw 8080` stores the bytes `90 1F`, which the network reads as port 36895. Always write `dw htons(PORT)`.
- **Restarting a server gives `-EADDRINUSE`** for about a minute after it stopped, because old connections linger in `TIME_WAIT`. Set `SO_REUSEADDR` with [[sys_setsockopt]] before binding.
- `INADDR_LOOPBACK` accepts connections only from this machine; `INADDR_ANY` accepts them on every network interface.
- Port 0 lets the kernel choose a free port; read it back with `getsockname` (number 51) through [[sys]].
- Clients usually do not bind: [[sys_connect]] picks a local port automatically.

## Under the hood
```nasm
    ; sys_bind rbx, addr, 16  expands to:
    sys SYS_bind, rbx, addr, 16
```

## See also
- [[sys_socket]], [[sys_listen]], [[sys_accept]]
- [[sys_setsockopt]]: `SO_REUSEADDR`
- [[sys_connect]]: the client side, same `sockaddr_in`
- [[Socket Constants]]
- [[Recipe - TCP Server]], [[Example - echo_server]]
