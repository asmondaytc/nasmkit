---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_send

Send data on a connected socket. A shortcut for [[sys_sendto]] with no flags and no address.

**Syscall:** number 44 (`SYS_sendto`) · `man 2 send` · `ssize_t send(int sockfd, const void *buf, size_t len, int flags);` with flags = 0

## Syntax
```nasm
sys_send FD, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a connected socket | register, `qword [mem]` |
| `BUF` | data to send | label, register |
| `LEN` | number of bytes | register, immediate, `equ` constant |

## Result
- `rax` = bytes sent. On TCP this can be **less than `LEN`** when the send buffer is nearly full.
- `rax` = `-errno`: `-EPIPE` (32, the peer closed; also raises `SIGPIPE`, which kills the program by default), `-ECONNRESET` (104), `-ENOTCONN` (107, not connected), `-EAGAIN` (11, non-blocking and the buffer is full), `-EINTR` (4). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8, r9
- **Preserves:** everything else

## Example
A client sends `ping` to a server in the same process:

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
- **Loop on short sends** for large buffers: advance the pointer by `rax`, reduce the length, and send again until done.
- On a socket, `sys_send fd, buf, len` and `sys_write fd, buf, len` do the same thing. `send` exists for the flags, which this macro sets to 0; use [[sys_sendto]] with 0 address arguments to pass flags such as `MSG_NOSIGNAL` (0x4000).
- **`SIGPIPE`:** sending to a closed connection kills a program that has not ignored the signal. For servers, use [[sys_sendto]] with `MSG_NOSIGNAL` so a vanished client gives `-EPIPE` instead.
- TCP is a byte stream: one send can arrive as several receives, and several sends as one.

## Under the hood
```nasm
    ; sys_send r13, msg, msg_len  expands to:
    sys SYS_sendto, r13, msg, msg_len, 0, 0, 0
```

## See also
- [[sys_recv]]: the receiving side
- [[sys_sendto]]: with flags or a destination
- [[sys_write]]: equivalent on sockets
- [[sys_connect]], [[sys_accept]]
