---
tags: [layer, sockets]
file: include/net.inc
---
# net.inc

TCP networking without the C library: turn names into addresses (hosts file and real DNS queries), connect to a server with a time limit, run a server, and send and receive reliably. The routines are in `libnasmkit.a` and use only system calls, so they work in `_start` programs as well as `main` programs. IPv4 only.

```nasm
%include "net.inc"
```

## When to use it
- A client: [[tcp_connect]] `"example.com", 80`, then [[sock_send_all]] and [[sock_recv]]. See [[Example - http_get]].
- A server: [[tcp_listen]], then [[tcp_accept]] in a loop, often with [[sys_fork]] per client. See [[Application - httpd]] and [[Recipe - TCP Client and Server]].
- Text protocols (HTTP, SMTP, your own): read lines from the socket with [[reader_init]] / [[read_line]] of [[file.inc]], made safe against silent clients with [[sock_timeout]].
- Only the address: [[resolve]], [[ip_parse]], [[ip_format]].
- For UDP, Unix sockets, non-blocking servers with `epoll`, or socket options not covered here, use the `sys_*` macros of [[syscalls.inc]] ([[sys_socket]], [[sys_sendto]], [[sys_epoll_wait]] ...); `net.inc` sockets are ordinary file descriptors and mix freely with them.

## What it includes
- [[syscalls.inc]], [[io.inc]] and [[proc.inc]], so [[jerr]], [[or_die]], [[print_cstr]], `proc` and `.if` come with it.
- A few numbers that [[syscalls.inc]] does not define, each only if it is not defined yet: `SYS_rt_sigaction`, `SYS_sendfile`, `SYS_shutdown`, `SYS_getsockname`, `SYS_getpeername`, `SYS_accept4`, `SYS_openat2`, `SOCK_NONBLOCK`, `SOCK_CLOEXEC`, `SO_ERROR`, `SO_RCVTIMEO`, `SO_SNDTIMEO`, `MSG_NOSIGNAL`, `SHUT_WR`, `POLLERR`, `POLLHUP`, `SIGPIPE`, `SIG_IGN`, `SOCKADDR_IN_SIZE`, and `NK_CONNECT_TIMEOUT` (10000, the default of [[tcp_connect]]). See [[Socket Constants]].

## Linking
`nkbuild` always links `libnasmkit.a`; `net.o` (and `file.o`, `args.o` for the lookups) are pulled in when you use these macros. No libc. See [[Building with nkbuild#Linking rules]].

## Registers
All macros call System V routines: they clobber **rax, rcx, rdx, rsi, rdi, r8–r11** and preserve rbx, rbp, r12–r15. [[tcp_accept]] returns two more values in `rdx` and `rcx`: copy them before the next macro call.

## Addresses: network byte order
An IPv4 address is a 32-bit value in **network byte order**, as it is stored in a `sockaddr_in`: the first number of `a.b.c.d` in the lowest byte. `127.0.0.1` is `0x0100007F`, which is `INADDR_LOOPBACK`. Every macro here takes and returns addresses in that form, so they pass between [[ip_parse]], [[resolve]], [[tcp_listen]], [[tcp_accept]] and [[ip_format]] without conversion. **Ports**, on the other hand, are plain numbers (8080), and the routines swap their bytes themselves.

## Errors
Like system calls, every macro returns `-errno` in `rax` on failure: test with [[jerr]], [[or_die]] or `test rax, rax` / `js`. The ones you meet most:

| Error | From | Meaning |
|---|---|---|
| `-ENOENT` (2) | [[resolve]], [[tcp_connect]] | no such host name |
| `-ETIMEDOUT` (110) | [[resolve]], [[tcp_connect]], [[sock_recv]] | no answer in time |
| `-ECONNREFUSED` (111) | [[tcp_connect]] | nothing listens on that port |
| `-EADDRINUSE` (98) | [[tcp_listen]] | the port is taken |
| `-EPIPE` (32), `-ECONNRESET` (104) | [[sock_send_all]], [[sock_recv]] | the other side has gone |
| `-EAGAIN` (11) | reads and writes after [[sock_timeout]] | the time limit ran out |

## Macros
| Macro | What it does |
|---|---|
| [[ip_parse]] | `"a.b.c.d"` → address, or `-EINVAL` |
| [[ip_format]] | address → `"a.b.c.d"` in a 16-byte buffer |
| [[resolve]] | host name → address: numeric, `/etc/hosts`, then a DNS query |
| [[tcp_connect]] | connect to HOST, PORT with a timeout (default 10 s) → socket |
| [[tcp_listen]] | socket + `SO_REUSEADDR` + bind + listen → listening socket |
| [[tcp_accept]] | next client → socket, `rdx` = its address, `rcx` = its port |
| [[sock_port]] | the local port of a socket (after listening on port 0) |
| [[sock_send_all]] | send a whole buffer; `-EPIPE` instead of SIGPIPE |
| [[sock_recv]] | receive with an optional timeout; 0 = the other side closed |
| [[sock_timeout]] | time limit for every later read and write on a socket |

## Minimal program
A client and a server in one program: the server is a child process.
```nasm
; l_net.asm - net.inc: a server in a child process, a client asks it
%include "net.inc"
%include "fmt.inc"

section .bss
buf:  resb 256
text: resb 16

section .text
global _start
_start:
    tcp_listen 0, INADDR_LOOPBACK       ; any free port, this machine only
    or_die "tcp_listen"
    mov r12, rax
    sock_port r12
    mov r13, rax
    sys_fork
    test rax, rax
    jz .server

    ; ---- the client ----
    tcp_connect "localhost", r13        ; name -> /etc/hosts -> 127.0.0.1
    or_die "tcp_connect"
    mov rbx, rax
    sock_send_all rbx, "what time is it?", 16
    sock_recv rbx, buf, 256, 2000       ; at most 2 seconds
    or_die "sock_recv"
    print "client got: %S\n", buf, rax
    sys_close rbx
    sys_wait 0
    sys_exit 0

    ; ---- the server: one client, then it ends ----
.server:
    tcp_accept r12
    or_die "tcp_accept"
    mov rbx, rax
    ip_format rdx, text
    sock_recv rbx, buf, 256
    print "server: %S from %s\n", buf, rax, text
    sock_send_all rbx, "time for a break", 16
    sys_close rbx
    sys_exit 0
```
```text
server: what time is it? from 127.0.0.1
client got: time for a break
```

## Lines from a socket
[[reader_init]] and [[read_line]] of [[file.inc]] only call `read` on a descriptor, so they work on a socket exactly as on a file or a pipe; `make test` checks it (`hello\r\n` comes back as `hello\r`: strip the `\r` of network protocols yourself). Two things are different from a file:
- the reader has no time limit: call [[sock_timeout]] first, and `read_line` returns `-EAGAIN` when a client goes quiet in the middle of a line;
- the reader keeps up to 64 KiB of what arrived; if the protocol switches from lines to raw bytes (an HTTP body after the headers), take the rest from the reader's buffer first (`NkReader.pos` to `NkReader.len`, see [[file.inc#The NkReader structure]]).

## Notes
- Every socket made by these macros is close-on-exec: a server that runs other programs does not leak connections into them.
- `net.inc` does not set any signal handling. A server that writes with [[sys_write]] or `sendfile` (not [[sock_send_all]]) should ignore SIGPIPE, as [[Application - httpd]] does.
- [[resolve]] reads `$NK_HOSTS` and `$NK_RESOLV_CONF` (other files instead of `/etc/hosts` and `/etc/resolv.conf`, for tests) only after [[args_init]].
- The whole layer is tested without internet access: a fake DNS server in Python, our own servers on ports the kernel picks. See [[Running the Tests]].

## Externs
From `lib/net.asm`: [[nk_ip_parse]], [[nk_ip_format]], [[nk_resolve]], [[nk_tcp_connect]], [[nk_tcp_listen]], [[nk_tcp_accept]], [[nk_sock_port]], [[nk_sock_send_all]], [[nk_sock_recv]], [[nk_sock_timeout]]. See [[libnasmkit Routines]].

## See also
- [[Recipe - TCP Client and Server]], [[Recipe - TCP Server]] (the same with bare system calls)
- [[Application - httpd]], [[Example - http_get]], [[Example - echo_server]]
- [[Socket Constants]], [[Errno Values]]
- [[file.inc]], [[syscalls.inc]]
