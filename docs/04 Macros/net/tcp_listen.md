---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# tcp_listen

Make a TCP server socket in one step: socket, `SO_REUSEADDR`, bind, listen. `rax` = the listening socket or `-errno`.

## Syntax
```nasm
tcp_listen PORT [, ADDRESS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PORT` | port to listen on, host byte order; 0 lets the kernel pick a free one (find it with [[sock_port]]) | immediate, register, `qword [mem]` |
| `ADDRESS` | local address in network byte order; default `INADDR_ANY` (every interface). `INADDR_LOOPBACK` = this machine only | immediate, register, `qword [mem]`, constant, or the result of [[ip_parse]] |

## Result
- `rax` = a listening, close-on-exec socket (backlog 128). Pass it to [[tcp_accept]].
- `rax` < 0: `-EADDRINUSE` (someone already listens on that port), `-EACCES` (ports below 1024 need root), `-EADDRNOTAVAIL` (the address is not one of this machine's).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; tcp_listen.asm - a listening socket on a port the kernel picks
%include "net.inc"
%include "fmt.inc"

section .text
global _start
_start:
    tcp_listen 0, INADDR_LOOPBACK       ; port 0: any free port
    or_die "tcp_listen"
    mov rbx, rax
    sock_port rbx
    mov r12, rax
    print "listening on 127.0.0.1:%d\n", r12

    ; a second socket on the same port fails
    tcp_listen r12, INADDR_LOOPBACK
    neg rax
    print "the same port again: error %d (EADDRINUSE is 98)\n", rax
    sys_close rbx
    sys_exit 0
```
```text
listening on 127.0.0.1:45383
the same port again: error 98 (EADDRINUSE is 98)
```
The port number is different on every run: the kernel picks a free one.

## Notes
- `SO_REUSEADDR` is set, so a restarted server can bind again at once even while old connections are in `TIME_WAIT`. It does not let two programs listen on the same port, as the example shows.
- Port 0 is handy for tests: no clash with anything else, and [[sock_port]] tells you the number.
- Prefer `INADDR_LOOPBACK` for programs that only this machine should reach.

## Under the hood
[[nk_tcp_listen]]: `socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC)`, `setsockopt(SO_REUSEADDR)`, `bind` with a `sockaddr_in` built on the stack (the port byte-swapped), `listen(128)`. On error the socket is closed and the error returned.

## See also
- [[tcp_accept]], [[sock_port]], [[tcp_connect]]
- [[Recipe - TCP Client and Server]], [[Application - httpd]]
- [[sys_socket]], [[sys_bind]], [[sys_listen]] (the separate steps)
- [[net.inc]]
