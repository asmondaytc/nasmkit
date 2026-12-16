---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_recvfrom

Receive data from a socket, and optionally learn who sent it. For UDP this reads one datagram and the sender's address.

**Syscall:** number 45 (`SYS_recvfrom`) · `man 2 recvfrom` · `ssize_t recvfrom(int sockfd, void *buf, size_t len, int flags, struct sockaddr *src_addr, socklen_t *addrlen);`

## Syntax
```nasm
sys_recvfrom FD, BUF, LEN, FLAGS, ADDR, ADDRLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | socket | register, `qword [mem]` |
| `BUF` | where to store the data | label, register |
| `LEN` | size of `BUF` | register, immediate |
| `FLAGS` | usually 0. `MSG_DONTWAIT` (0x40) do not block; `MSG_PEEK` (0x2) look without removing; `MSG_WAITALL` (0x100) TCP: wait for the full `LEN` | immediate |
| `ADDR` | buffer for the sender's `struct sockaddr_in` (16 bytes), or 0 | label, register, 0 |
| `ADDRLEN` | address of a **32-bit** int: in = size of `ADDR`, out = bytes stored. 0 when `ADDR` is 0 | label, register, 0 |

## Result
- `rax` = bytes received.
- `rax` = 0: for TCP, the peer closed the connection. (A UDP datagram can also be empty.)
- `rax` = `-errno`: `-EAGAIN` (11, non-blocking and nothing there), `-EINTR` (4), `-ECONNREFUSED` (111, UDP: an earlier send was refused), `-ECONNRESET` (104, TCP reset by peer), `-ENOTCONN` (107), `-EFAULT` (14, `ADDRLEN` is not a valid address). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8, r9
- **Preserves:** everything else

## Example
The UDP exchange from [[sys_sendto]]; the receiver prints the sender's port:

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

## Notes
- **A datagram larger than `LEN` is truncated** and the rest is lost. Use a buffer as large as the largest message you expect (up to 65 507 bytes for UDP over IPv4).
- **Reset `ADDRLEN` before each call.** The kernel overwrites it with the size stored. With `sockaddr_in` it stays 16, but other address types differ.
- The sender's port at `ADDR + 2` is in network byte order: swap with `xchg al, ah`.
- To reply, pass the received `ADDR` straight to [[sys_sendto]].

## Under the hood
```nasm
    ; sys_recvfrom r12, buf, 64, 0, from, fromlen  expands to:
    sys SYS_recvfrom, r12, buf, 64, 0, from, fromlen
```

## See also
- [[sys_sendto]]
- [[sys_recv]]: when you do not need the sender
- [[sys_bind]]: give the receiver a known port
- [[sys_poll]]: wait with a timeout
