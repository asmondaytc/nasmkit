---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# tcp_connect

Open a TCP connection to a host and port: `rax` = the connected socket, or `-errno`. The host may be a name; the wait for the other side is limited.

## Syntax
```nasm
tcp_connect HOST, PORT [, TIMEOUT_MS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `HOST` | host name or numeric address, NUL-terminated (looked up with [[resolve]]) | a string literal, label, register, `qword [mem]` |
| `PORT` | port number 1–65535, normal (host) byte order | immediate, register, `qword [mem]` |
| `TIMEOUT_MS` | longest wait for the connection, in milliseconds; default 10000 | immediate, register, `qword [mem]` |

## Result
- `rax` = a connected, blocking, close-on-exec socket: use it with [[sock_send_all]], [[sock_recv]], [[sys_read]], [[sys_write]] or a [[read_line]] reader; close it with [[sys_close]].
- `rax` < 0: any error of [[resolve]] (`-ENOENT` unknown name ...), `-ECONNREFUSED` (nothing listens there), `-ETIMEDOUT` (no answer within `TIMEOUT_MS`), `-ENETUNREACH` / `-EHOSTUNREACH` (no route).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; tcp_connect.asm - connect, send a line, read the answer
;   A child process plays the server on 127.0.0.1 (tcp_listen, tcp_accept),
;   so the example runs anywhere.
%include "net.inc"
%include "fmt.inc"

section .bss
buf: resb 256

section .text
global _start
_start:
    ; a closed port first: the error comes back at once
    tcp_connect "127.0.0.1", 1, 2000
    jerr .refused
.refused:
    neg rax
    print "port 1: error %d (ECONNREFUSED is 111)\n", rax

    ; a server to talk to: listen on a free port, fork, the child answers
    tcp_listen 0, INADDR_LOOPBACK
    or_die "tcp_listen"
    mov r12, rax
    sock_port r12
    mov r13, rax                        ; the port the kernel chose
    sys_fork
    test rax, rax
    jz server

    tcp_connect "localhost", r13        ; a name: looked up in /etc/hosts
    or_die "tcp_connect"
    mov rbx, rax
    sock_send_all rbx, `ping\n`, 5
    sock_recv rbx, buf, 256, 2000       ; at most 2 s
    or_die "sock_recv"
    print "the server says: %S", buf, rax
    sys_close rbx
    sys_wait 0
    sys_exit 0

server:
    tcp_accept r12
    mov rbx, rax
    sock_recv rbx, buf, 256
    sock_send_all rbx, `pong\n`, 5
    sys_close rbx
    sys_exit 0
```
```text
port 1: error 111 (ECONNREFUSED is 111)
the server says: pong
```

## Notes
- A closed port on a reachable machine fails at once (the other side answers with a reset); a machine that does not answer at all is what the timeout is for. Without it, Linux would try for about two minutes.
- The timeout covers the connection only, not the name lookup ([[resolve]] has its own).
- The socket is back in blocking mode when it is returned. For a time limit on later reads, use [[sock_recv]] with a timeout or [[sock_timeout]].
- IPv4 only.

## Under the hood
[[nk_tcp_connect]] calls [[nk_resolve]], makes a socket with `SOCK_NONBLOCK | SOCK_CLOEXEC`, starts `connect` (which returns `-EINPROGRESS`), waits with `poll` for `POLLOUT` at most `TIMEOUT_MS`, reads the outcome with `getsockopt(SO_ERROR)`, and clears `O_NONBLOCK` with `fcntl`. On any error the socket is closed.

## See also
- [[tcp_listen]], [[tcp_accept]] (the server side)
- [[sock_send_all]], [[sock_recv]]
- [[Recipe - TCP Client and Server]], [[Example - http_get]]
- [[sys_connect]] (the bare system call)
- [[net.inc]]
