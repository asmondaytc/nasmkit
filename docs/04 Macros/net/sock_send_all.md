---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# sock_send_all

Send a whole buffer on a socket, however many `send` calls it takes: `rax` = the length, or `-errno`. A peer that has gone away gives `-EPIPE` instead of killing the program with SIGPIPE.

## Syntax
```nasm
sock_send_all FD, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a connected socket | immediate, register, `qword [mem]` |
| `BUF` | the bytes to send | a string literal, label, register, `qword [mem]` |
| `LEN` | how many | immediate, register, `qword [mem]` |

## Result
- `rax` = `LEN` when everything was handed to the kernel.
- `rax` < 0: `-EPIPE` or `-ECONNRESET` (the other side closed), `-EAGAIN` (a [[sock_timeout]] ran out while the other side read nothing). Part of the data may have been sent.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sock_send_all.asm - send 1 MiB through a socket and count what arrives
%include "net.inc"
%include "fmt.inc"

%define SIZE (1024 * 1024)

section .bss
big: resb SIZE
buf: resb 65536

section .text
global _start
_start:
    tcp_listen 0, INADDR_LOOPBACK
    or_die "tcp_listen"
    mov r12, rax
    sock_port r12
    mov r13, rax
    sys_fork
    test rax, rax
    jz .client

    tcp_accept r12
    or_die "tcp_accept"
    mov rbx, rax
    xor r14d, r14d                      ; bytes received
.recv:
    sock_recv rbx, buf, 65536
    test rax, rax
    jle .done                           ; 0: the client closed
    add r14, rax
    jmp .recv
.done:
    print "received %d bytes\n", r14
    ; the client is gone: sending now fails with EPIPE, no signal
    sock_send_all rbx, buf, 65536
    sock_send_all rbx, buf, 65536
    neg rax
    print "send to a closed peer: error %d (EPIPE 32 or ECONNRESET 104)\n", rax
    sys_wait 0
    sys_exit 0

.client:
    tcp_connect "127.0.0.1", r13
    or_die "tcp_connect"
    mov rbx, rax
    sock_send_all rbx, big, SIZE        ; loops until all is sent
    mov r14, rax
    print "sock_send_all returned %d\n", r14
    sys_close rbx
    sys_exit 0
```
```text
sock_send_all returned 1048576
received 1048576 bytes
send to a closed peer: error 32 (EPIPE 32 or ECONNRESET 104)
```

## Notes
- `send` on a socket may take fewer bytes than offered when the socket buffer is full (a slow reader, large data): this macro loops until all of it is gone. Plain [[sys_write]] in a loop does the same but can raise SIGPIPE.
- "Sent" means "in the kernel's buffer". To know that the other side got it, it has to answer.
- Works on any socket type; for UDP each call is one datagram, so loop only matters for TCP.

## Under the hood
[[nk_sock_send_all]] calls `sendto(fd, buf, left, MSG_NOSIGNAL, NULL, 0)` until nothing is left; `EINTR` is retried.

## See also
- [[sock_recv]], [[sock_timeout]]
- [[sys_send]], [[sys_sendto]]
- [[net.inc]]
