---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_recv

Receive data from a connected socket. A shortcut for [[sys_recvfrom]] with no flags and no address.

**Syscall:** number 45 (`SYS_recvfrom`) · `man 2 recv` · `ssize_t recv(int sockfd, void *buf, size_t len, int flags);` with flags = 0

## Syntax
```nasm
sys_recv FD, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a connected socket | register, `qword [mem]` |
| `BUF` | where to store the data | label, register |
| `LEN` | size of `BUF` | register, immediate |

## Result
- `rax` > 0: bytes received, possibly fewer than `LEN`.
- `rax` = 0: **the peer closed the connection** (end of file).
- `rax` = `-errno`: `-ECONNRESET` (104, the peer reset the connection), `-EAGAIN` (11, non-blocking and nothing there), `-EINTR` (4), `-ENOTCONN` (107), `-ETIMEDOUT` (110). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8, r9
- **Preserves:** everything else

## Example
The server side receives `ping`, then sees 0 after the client closes:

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

## Notes
- **TCP has no message boundaries.** A receive returns whatever has arrived: part of what the peer sent, or several sends joined together. Protocols need their own framing (a length prefix or a delimiter such as a newline).
- **Treat 0 and errors as "connection over"**: `test rax, rax` / `jle .done`, as [[Example - echo_server]] does.
- On a socket, [[sys_read]] behaves the same. Use [[sys_recvfrom]] to pass flags such as `MSG_DONTWAIT` or `MSG_PEEK`.
- It blocks until data arrives. Use [[sys_poll]] for a timeout.

## Under the hood
```nasm
    ; sys_recv r14, buf, 64  expands to:
    sys SYS_recvfrom, r14, buf, 64, 0, 0, 0
```

## See also
- [[sys_send]]
- [[sys_recvfrom]]: with flags or the sender's address
- [[sys_read]]
- [[sys_poll]]
- [[Example - echo_server]]
