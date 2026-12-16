---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# sock_port

Ask which local port a socket has: `rax` = the port number (host byte order) or `-errno`. Mostly for servers started on port 0.

## Syntax
```nasm
sock_port FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a socket | immediate, register, `qword [mem]` |

## Result
- `rax` = the port, 0–65535.
- `rax` < 0: `-ENOTSOCK` (not a socket), `-EBADF`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sock_port.asm - which port did the kernel give us?
%include "net.inc"
%include "fmt.inc"

section .text
global _start
_start:
    tcp_listen 0                        ; any free port, every interface
    or_die "tcp_listen"
    mov rbx, rax
    sock_port rbx                       ; rax = the port, host byte order
    or_die "sock_port"
    mov r12, rax
    print "got port %d\n", r12
    sys_open "/", O_RDONLY, 0           ; a directory: not a socket
    sock_port rax
    neg rax
    print "sock_port on a directory: error %d (ENOTSOCK is 88)\n", rax
    sys_exit 0
```
```text
got port 33223
sock_port on a directory: error 88 (ENOTSOCK is 88)
```
The port number is different on every run: the kernel picks a free one.

## Notes
- After `tcp_listen 0` the kernel has chosen a free port; print it so clients can find the server (`httpd -p 0` does this).
- On a connected client socket it gives the client's own (temporary) port.

## Under the hood
[[nk_sock_port]] calls `getsockname` and byte-swaps the port of the `sockaddr_in`.

## See also
- [[tcp_listen]]
- [[net.inc]]
