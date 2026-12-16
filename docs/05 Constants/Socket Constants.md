---
tags: [constants]
source: include/syscalls.inc
---
# Socket Constants

Address families, socket types, socket options, IPv4 addresses and the `htons()` byte-order helper, for [[sys_socket]], [[sys_bind]], [[sys_connect]] and [[sys_setsockopt]] (all defined in [[syscalls.inc]]).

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
- [[Recipe - TCP Server]]
- [[Example - echo_server]]
- [[sys_socket]], [[sys_bind]], [[sys_listen]], [[sys_accept]], [[sys_connect]]
- [[Errno Values]]: `EADDRINUSE`, `ECONNREFUSED`, `ECONNRESET`
