---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_sendto

Send data on a socket, optionally to a given address. For UDP this is how you send a datagram to a destination; for a connected socket it works like [[sys_send]].

**Syscall:** number 44 (`SYS_sendto`) · `man 2 sendto` · `ssize_t sendto(int sockfd, const void *buf, size_t len, int flags, const struct sockaddr *dest_addr, socklen_t addrlen);`

## Syntax
```nasm
sys_sendto FD, BUF, LEN, FLAGS, ADDR, ADDRLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | socket | register, `qword [mem]` |
| `BUF` | data to send | label, register |
| `LEN` | number of bytes | register, immediate, `equ` constant |
| `FLAGS` | usually 0. `MSG_DONTWAIT` (0x40) non-blocking for this call; `MSG_NOSIGNAL` (0x4000) return `-EPIPE` instead of raising `SIGPIPE` | immediate |
| `ADDR` | destination `struct sockaddr_in`, or 0 on a connected socket | label, register, 0 |
| `ADDRLEN` | 16, or 0 when `ADDR` is 0 | immediate |

The `MSG_*` flags are not defined in `syscalls.inc` ([[net.inc]] defines `MSG_NOSIGNAL`). The `sockaddr_in` layout is in [[sys_bind#struct sockaddr_in (16 bytes)]].

## Result
- `rax` = bytes sent. For UDP the whole datagram is sent or nothing; for TCP it can be fewer than `LEN`.
- `rax` = `-errno`: `-EMSGSIZE` (90, datagram too large, over about 64 KiB), `-EAGAIN` (11, would block), `-EPIPE` (32, TCP connection closed), `-ECONNREFUSED` (111, an earlier UDP datagram got "port unreachable"), `-EDESTADDRREQ` (89, no address on an unconnected socket), `-ENOTCONN` (107), `-EBADF` (9). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8, r9
- **Preserves:** everything else

## Example
One process with two UDP sockets: a bound receiver and a sender:

```nasm
%include "io.inc"

%define PORT 47805

section .data
addr: dw AF_INET, htons(PORT)   ; receiver's address
      dd INADDR_LOOPBACK
      dq 0
from:    times 16 db 0          ; recvfrom stores the sender here
fromlen: dd 16                  ; in/out: size of from

section .bss
buf: resb 64

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_DGRAM, 0
    or_die "socket"
    mov r12, rax                ; receiver
    sys_bind r12, addr, 16
    or_die "bind"

    sys_socket AF_INET, SOCK_DGRAM, 0
    or_die "socket"
    mov r13, rax                ; sender (gets a random port on first send)

    sys_sendto r13, msg, msg_len, 0, addr, 16
    or_die "sendto"

    sys_recvfrom r12, buf, 64, 0, from, fromlen
    or_die "recvfrom"
    mov rbx, rax
    print_lit "received "
    print_udec rbx
    print_lit " bytes from 127.0.0.1:"
    movzx eax, word [from + 2]
    xchg al, ah                 ; ntohs
    print_udec rax
    print_lit ": "
    sys_write STDOUT, buf, rbx
    sys_exit 0

section .rodata
msg: db "hello over UDP", 10
msg_len equ $ - msg
```
```text
received 15 bytes from 127.0.0.1:43370: hello over UDP
```
(the sender's port is chosen by the kernel)

## Notes
- **UDP gives no delivery guarantee.** Datagrams can be lost or reordered on a real network; a successful `sendto` only means the datagram left this machine.
- An unbound UDP socket gets a random local port on its first send. [[sys_bind]] it first if the peer needs to reply to a known port.
- **Writing to a TCP socket whose peer has closed** raises `SIGPIPE`, which kills the program. Pass `MSG_NOSIGNAL` (0x4000) in `FLAGS` to get `-EPIPE` instead.
- Six arguments: r10, r8 and r9 are clobbered too.

## Under the hood
```nasm
    ; sys_sendto r13, msg, msg_len, 0, addr, 16  expands to:
    sys SYS_sendto, r13, msg, msg_len, 0, addr, 16
```

## See also
- [[sys_recvfrom]]: the receiving side
- [[sys_send]]: for connected sockets
- [[sys_socket]], [[sys_bind]]
- [[Socket Constants]]
