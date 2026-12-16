---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# sock_recv

Receive whatever has arrived on a socket, waiting at most a given time: `rax` = byte count, 0 when the other side closed, `-ETIMEDOUT` or `-errno`.

## Syntax
```nasm
sock_recv FD, BUF, SIZE [, TIMEOUT_MS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a connected socket | immediate, register, `qword [mem]` |
| `BUF` | where the data goes | label, register, `qword [mem]` |
| `SIZE` | room in BUF | immediate, register, `qword [mem]` |
| `TIMEOUT_MS` | longest wait in milliseconds; default -1 = no limit; 0 = only what is already there | immediate, register, `qword [mem]` |

## Result
- `rax` > 0: that many bytes are in `BUF` (not NUL-terminated).
- `rax` = 0: the other side closed the connection (end of data).
- `rax` = `-ETIMEDOUT` (-110): nothing arrived within `TIMEOUT_MS`.
- other negative values: `-ECONNRESET` and the like.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sock_recv.asm - receive with a time limit
%include "net.inc"
%include "fmt.inc"
%include "time.inc"

section .bss
buf: resb 100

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
    mov rbx, rax
.again:
    sock_recv rbx, buf, 100, 300        ; wait at most 300 ms
    cmp rax, -ETIMEDOUT
    je .timeout
    test rax, rax
    jz .closed
    print "got %d bytes: %S\n", rax, buf, rax
    jmp .again
.timeout:
    print "nothing for 300 ms\n"
    jmp .again
.closed:
    print "the client closed the connection\n"
    sys_wait 0
    sys_exit 0

.client:                                ; "one", a pause, "two", close
    tcp_connect "127.0.0.1", r13
    mov rbx, rax
    sock_send_all rbx, "one", 3
    sleep_ms 500
    sock_send_all rbx, "two", 3
    sys_close rbx
    sys_exit 0
```
```text
got 3 bytes: one
nothing for 300 ms
got 3 bytes: two
the client closed the connection
```

## Notes
- TCP is a byte stream, not a sequence of messages: one `send` of 100 bytes may arrive as 60 + 40, and two sends may arrive together. Read in a loop, or read lines with [[read_line]].
- The time limit is for **this** call. For a deadline over a whole exchange, compute the time left before each call (with [[time_mono]]).

## Under the hood
[[nk_sock_recv]]: with a timeout, `poll` for `POLLIN` first (`EINTR` retried); then `recvfrom(fd, buf, size, 0, NULL, NULL)`.

## See also
- [[sock_send_all]], [[sock_timeout]]
- [[sys_recv]], [[sys_poll]]
- [[net.inc]]
