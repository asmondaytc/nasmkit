---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# tcp_accept

Wait for the next client on a listening socket: `rax` = its socket, `rdx` = its address, `rcx` = its port.

## Syntax
```nasm
tcp_accept LISTEN_FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `LISTEN_FD` | a socket from [[tcp_listen]] | immediate, register, `qword [mem]` |

## Result
- `rax` = the new connection's socket (blocking, close-on-exec), or `-errno` (`-EMFILE`: out of file descriptors, `-EBADF` ...).
- `rdx` = the client's IPv4 address in network byte order (show it with [[ip_format]]).
- `rcx` = the client's port, host byte order.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; tcp_accept.asm - accept three clients, show who they are
%include "net.inc"
%include "fmt.inc"

section .bss
text: resb 16

section .text
global _start
_start:
    tcp_listen 0, INADDR_LOOPBACK
    or_die "tcp_listen"
    mov r12, rax
    sock_port r12
    mov r13, rax
    ; three clients in a child process
    sys_fork
    test rax, rax
    jnz .serve
    mov rbx, 3
.client:
    tcp_connect "127.0.0.1", r13
    sys_close rax
    dec rbx
    jnz .client
    sys_exit 0

.serve:
    mov rbx, 1
.next:
    tcp_accept r12                      ; rax = socket, rdx = address, rcx = port
    or_die "tcp_accept"
    mov r14, rax
    mov r15, rcx
    ip_format rdx, text
    cmp r15, 1024                       ; client ports are high, the
    setae al                            ; exact numbers vary from run to run
    movzx eax, al
    print "client %d from %s, port above 1023: %d\n", rbx, text, rax
    sys_close r14
    inc rbx
    cmp rbx, 3
    jbe .next
    sys_wait 0
    sys_exit 0
```
```text
client 1 from 127.0.0.1, port above 1023: 1
client 2 from 127.0.0.1, port above 1023: 1
client 3 from 127.0.0.1, port above 1023: 1
```

## Notes
- Copy `rdx` and `rcx` right away: the next macro call clobbers them.
- Interrupted calls (`EINTR`) and connections the client gave up on before they were accepted (`ECONNABORTED`) are retried inside, so a server loop sees only real errors.
- On `-EMFILE` a server should pause briefly before trying again, or it spins: see [[Application - httpd]].
- Serving one client at a time is the simplest server; [[sys_fork]] per client lets a slow client not block the others (see [[Recipe - TCP Client and Server]]).

## Under the hood
[[nk_tcp_accept]] calls `accept4(fd, &addr, &len, SOCK_CLOEXEC)` and takes the address and port out of the `sockaddr_in` it filled in.

## See also
- [[tcp_listen]], [[ip_format]]
- [[sys_accept]] (the bare system call)
- [[net.inc]]
