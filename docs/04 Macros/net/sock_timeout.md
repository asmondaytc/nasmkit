---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# sock_timeout

Give every later blocking read and write on a socket a time limit: after `MS` milliseconds without progress they fail with `-EAGAIN`. This also makes the [[read_line]] reader of [[file.inc]] time out on a socket.

## Syntax
```nasm
sock_timeout FD, MS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a socket | immediate, register, `qword [mem]` |
| `MS` | the limit in milliseconds; 0 = no limit (the default of every socket) | immediate, register, `qword [mem]` |

## Result
- `rax` = 0, or `-errno` (`-ENOTSOCK`, `-EBADF`).
- Afterwards: [[sys_read]], [[read_line]], [[sock_recv]] without a timeout, [[sys_write]] and [[sock_send_all]] return `-EAGAIN` (-11) when the limit runs out.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sock_timeout.asm - read_line on a socket, with a time limit
%include "net.inc"
%include "file.inc"
%include "fmt.inc"
%include "time.inc"

section .bss
rd: resb NkReader_size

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
    sock_timeout rbx, 400               ; reads give up after 400 ms
    reader_init rd, rbx                 ; the file.inc line reader
.line:
    read_line rd                        ; rax = line, 0 at the end, -errno
    cmp rax, -EAGAIN
    je .slow
    test rax, rax
    jle .done
    print "line: %S\n", rax, rdx
    jmp .line
.slow:
    print "no complete line within 400 ms: giving up\n"
.done:
    sys_close rbx
    sys_wait 0
    sys_exit 0

.client:                                ; two lines, then half a line and silence
    tcp_connect "127.0.0.1", r13
    mov rbx, rax
    sock_send_all rbx, `first\nsecond\nthi`, 16
    sleep_ms 1000
    sys_exit 0
```
```text
line: first
line: second
no complete line within 400 ms: giving up
```

## Notes
- **Lines from a socket:** [[reader_init]] and [[read_line]] only call `read`, so they work on a socket unchanged (as in the example); without `sock_timeout` a client that sends half a line and then nothing blocks `read_line` for ever.
- The limit is per system call: a client that sends one byte every few seconds never trips it. To limit a whole request, add a deadline of your own; [[Application - httpd]] uses `alarm` for that.
- `read_line` reports the timeout as `rax = -EAGAIN`; the part of a line that did arrive stays in the reader's buffer.

## Under the hood
[[nk_sock_timeout]] sets the socket options `SO_RCVTIMEO` and `SO_SNDTIMEO` to a `struct timeval` (seconds, microseconds).

## See also
- [[sock_recv]], [[read_line]]
- [[sys_setsockopt]]
- [[net.inc]]
