---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_accept

Take the next waiting client connection from a listening socket and return a new socket descriptor for talking to that client.

**Syscall:** number 43 (`SYS_accept`) · `man 2 accept` · `int accept(int sockfd, struct sockaddr *addr, socklen_t *addrlen);`

## Syntax
```nasm
sys_accept FD, ADDR, ADDRLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | the listening socket | register, `qword [mem]` |
| `ADDR` | where to store the client's address (`struct sockaddr_in`, 16 bytes), or 0 if you do not need it | label, register, 0 |
| `ADDRLEN` | address of a **32-bit** int: in = size of the `ADDR` buffer, out = bytes stored. 0 if `ADDR` is 0 | label, register, 0 |

## Result
- `rax` = a **new** socket descriptor connected to the client. The listening socket stays open for the next client.
- `rax` = `-errno`: `-EAGAIN` (11, non-blocking socket and no client waiting), `-EINTR` (4), `-EINVAL` (22, not listening), `-EMFILE` (24, too many open files), `-ECONNABORTED` (103, the client gave up while queued), `-EBADF` (9), `-ENOTSOCK` (88). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
A complete TCP exchange in one process. Because connect completes as soon as the server is listening, the program can connect first and accept afterwards:

```nasm
; One process plays server and client over 127.0.0.1.
; connect() to a listening socket completes at once (the kernel queues it),
; so accept() afterwards finds it waiting: no fork needed.
%include "io.inc"

%define PORT 47803

section .data
addr: dw AF_INET, htons(PORT)
      dd INADDR_LOOPBACK
      dq 0
one:  dd 1
peer:    times 16 db 0          ; filled by accept
peerlen: dd 16                  ; in: size of peer, out: bytes stored

section .bss
buf: resb 64

section .text
global _start
_start:
    ; server: socket, bind, listen
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov r12, rax
    sys_setsockopt r12, SOL_SOCKET, SO_REUSEADDR, one, 4
    sys_bind r12, addr, 16
    or_die "bind"
    sys_listen r12, 4
    or_die "listen"

    ; client: socket, connect
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov r13, rax
    sys_connect r13, addr, 16
    or_die "connect"

    ; server: accept the queued connection
    sys_accept r12, peer, peerlen
    or_die "accept"
    mov r14, rax                ; r14 = connected socket on the server side
    print_lit "accepted client from port "
    movzx eax, word [peer + 2]  ; sin_port, network order
    xchg al, ah                 ; ntohs
    print_udec rax
    print_nl

    sys_send r13, msg, msg_len  ; client -> server
    or_die "send"
    sys_recv r14, buf, 64
    or_die "recv"
    mov rbx, rax
    print_lit "server received: "
    sys_write STDOUT, buf, rbx

    sys_close r13               ; client hangs up ...
    sys_recv r14, buf, 64       ; ... so the server reads 0
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "after close, recv returned "
    print_sdec r15
    print_nl
    sys_exit 0

section .rodata
msg: db "ping", 10
msg_len equ $ - msg
```
```text
accepted client from port 36144
server received: ping
after close, recv returned 0
```
(the client port is chosen by the kernel and differs per run)

## Notes
- **It blocks** until a client connects, unless the socket is non-blocking.
- **`ADDRLEN` must be initialised** to the buffer size before each call, and it is a `dd`, not a `dq`. Passing a value instead of an address (`sys_accept fd, peer, 16`) fails with `-EFAULT`.
- The client's port in `ADDR + 2` is in network byte order: swap the bytes (`xchg al, ah`) before printing.
- **Errors here are usually not fatal for a server.** Report and accept again, as [[Example - echo_server]] does. Save `rax` before printing a message, then restore it for [[eprint_errno]]: [[eprint_lit]] overwrites `rax`.
- Close the client descriptor when done with it; a server that forgets runs out of descriptors (`-EMFILE`).
- `accept4` (number 288) takes a fourth flags argument (`O_NONBLOCK`, `O_CLOEXEC`) for the new socket; use it with [[sys]].

## Under the hood
```nasm
    ; sys_accept r12, peer, peerlen  expands to:
    sys SYS_accept, r12, peer, peerlen
```

## See also
- [[sys_listen]], [[sys_bind]], [[sys_socket]]
- [[sys_recv]], [[sys_send]], [[sys_read]], [[sys_write]]
- [[sys_fork]]: one process per client
- [[sys_poll]]: wait on several sockets
- [[Recipe - TCP Server]], [[Example - echo_server]]
