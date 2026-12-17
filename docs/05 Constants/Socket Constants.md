---
tags: [constants]
source: include/syscalls.inc, include/net.inc
---
# Socket Constants

Address families, socket types, socket options, IPv4 addresses and the `htons()` byte-order helper, for [[sys_socket]], [[sys_bind]], [[sys_connect]] and [[sys_setsockopt]] (defined in [[syscalls.inc]]; the last table's in [[net.inc]]).

## Families and types
| Name | Value | Meaning |
|---|---|---|
| `AF_UNIX` | 1 | local sockets, addressed by a path |
| `AF_INET` | 2 | IPv4 |
| `SOCK_STREAM` | 1 | a reliable byte stream (TCP for `AF_INET`) |
| `SOCK_DGRAM` | 2 | separate datagrams (UDP for `AF_INET`) |

The third argument of [[sys_socket]], the protocol, is normally 0 (the default for the type).

## Socket options
| Name | Value | Meaning |
|---|---|---|
| `SOL_SOCKET` | 1 | the `LEVEL` for generic socket options |
| `SO_REUSEADDR` | 2 | allow `bind` to a port that still has connections in `TIME_WAIT`; set it on servers before [[sys_bind]] |

Options take a pointer to the value and its length: `sys_setsockopt fd, SOL_SOCKET, SO_REUSEADDR, one, 4` with `one: dd 1`.

## IPv4 addresses
| Name | Value | Meaning |
|---|---|---|
| `INADDR_ANY` | 0 | 0.0.0.0: listen on every interface |
| `INADDR_LOOPBACK` | 0x0100007F | 127.0.0.1, already in network byte order *as stored by `dd`* on x86 |
| `htons(x)` | `((x >> 8) & 0xFF) \| ((x & 0xFF) << 8)` | swap the two bytes of a 16-bit port number: host order to network order |

Networks send numbers big-endian (most significant byte first); x86 stores them little-endian. A port number in a `sockaddr_in` must therefore have its bytes swapped: `dw htons(8080)` stores the bytes `1F 90`. `htons` works at assembly time on constants; for a port in a register use `xchg al, ah` or `rol ax, 8`. For an address given as four numbers a.b.c.d, write `db a, b, c, d`.

## More from net.inc
[[net.inc]] defines these too (each only if it is not defined already), for its own routines and for programs that go one step below its macros:

| Name | Value | Meaning |
|---|---|---|
| `SOCK_NONBLOCK` | 0x800 | [[sys_socket]] type flag: the socket starts non-blocking |
| `SOCK_CLOEXEC` | 0x80000 | [[sys_socket]] type flag: closed when the program runs another with `execve` |
| `SO_ERROR` | 4 | [[sys_getsockopt]]: the result of a non-blocking `connect` (0 or an errno) |
| `SO_RCVTIMEO`, `SO_SNDTIMEO` | 20, 21 | read / write time limit, a `struct timeval` (see [[sock_timeout]]) |
| `MSG_NOSIGNAL` | 0x4000 | [[sys_sendto]] flag: a closed peer gives `-EPIPE`, no SIGPIPE |
| `SHUT_WR` | 1 | `shutdown`: no more sending (the other side reads end of data) |
| `POLLERR`, `POLLHUP` | 0x8, 0x10 | [[sys_poll]] results: error, hang-up |
| `SIGPIPE`, `SIG_IGN` | 13, 1 | the signal a write to a closed socket raises; the "ignore" handler |
| `SOCKADDR_IN_SIZE` | 16 | `sizeof(struct sockaddr_in)` |
| `NK_CONNECT_TIMEOUT` | 10000 | default time limit of [[tcp_connect]], in ms |
| `SYS_rt_sigaction`, `SYS_sendfile`, `SYS_shutdown`, `SYS_getsockname`, `SYS_getpeername`, `SYS_accept4`, `SYS_openat2` | 13, 40, 48, 51, 52, 288, 437 | system call numbers, for `sys NUMBER, args...` ([[sys]]) |

## struct sockaddr_in
16 bytes, used by [[sys_bind]], [[sys_connect]], [[sys_accept]] and [[sys_sendto]]:

| Offset | Size | Field | Byte order |
|---|---|---|---|
| 0 | 2 | `sin_family` = `AF_INET` | host (little-endian) |
| 2 | 2 | `sin_port` | network: use `htons()` |
| 4 | 4 | `sin_addr` | network: `INADDR_LOOPBACK`, `INADDR_ANY`, or `db a, b, c, d` |
| 8 | 8 | `sin_zero` | must be zero |

## Example
```nasm
; k_sock.asm - fill a sockaddr_in, bind a TCP socket to 127.0.0.1:8080
%include "io.inc"

section .data
addr:                               ; struct sockaddr_in, 16 bytes
    dw AF_INET                      ; sin_family  (host byte order)
    dw htons(8080)                  ; sin_port    (network byte order)
    dd INADDR_LOOPBACK              ; sin_addr    127.0.0.1
    dq 0                            ; sin_zero
one: dd 1

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov rbx, rax
    sys_setsockopt rbx, SOL_SOCKET, SO_REUSEADDR, one, 4
    or_die "setsockopt"
    sys_bind rbx, addr, 16
    or_die "bind"
    print_lit "bound to 127.0.0.1:8080, port bytes in memory: "
    movzx eax, word [addr + 2]
    print_hex rax, 4
    print_nl
    sys_close rbx
    sys_exit 0
```
```text
bound to 127.0.0.1:8080, port bytes in memory: 0x901f
```
The word reads back as `0x901f` because x86 loads the stored bytes `1F 90` little-endian; `0x1F90` = 8080.

## See also
- [[net.inc]]: TCP without building `sockaddr_in` by hand
- [[Recipe - TCP Server]]
- [[Example - echo_server]]
- [[sys_socket]], [[sys_bind]], [[sys_listen]], [[sys_accept]], [[sys_connect]]
- [[Errno Values]]: `EADDRINUSE`, `ECONNREFUSED`, `ECONNRESET`
