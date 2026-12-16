---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_connect

Connect a socket to a remote address. For TCP this performs the handshake with a server; for UDP it only sets the default destination.

**Syscall:** number 42 (`SYS_connect`) · `man 2 connect` · `int connect(int sockfd, const struct sockaddr *addr, socklen_t addrlen);`

## Syntax
```nasm
sys_connect FD, ADDR, ADDRLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | socket from [[sys_socket]] | register, `qword [mem]` |
| `ADDR` | address of the server's `struct sockaddr_in`: family, port in network order, IP | label, register |
| `ADDRLEN` | 16 for `sockaddr_in` | immediate |

The `sockaddr_in` layout and `htons` are explained in [[sys_bind#struct sockaddr_in (16 bytes)]].

## Result
- `rax` = 0: connected. Read and write the same descriptor.
- `rax` = `-errno`: `-ECONNREFUSED` (111, nothing listens on that port), `-ETIMEDOUT` (110, no answer), `-ENETUNREACH` (101), `-EHOSTUNREACH` (113), `-EINPROGRESS` (115, non-blocking socket: the handshake continues; wait with [[sys_poll]] for `POLLOUT`), `-EISCONN` (106, already connected), `-EAFNOSUPPORT` (97, wrong family in `ADDR`), `-EINTR` (4). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Connect to a port where nothing is listening:

```nasm
%include "io.inc"

%define PORT 47804              ; nothing listens here

section .data
addr: dw AF_INET, htons(PORT)
      dd INADDR_LOOPBACK
      dq 0

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov rbx, rax
    sys_connect rbx, addr, 16
    jerr .failed
    print_lit "connected", 10
    sys_exit 0
.failed:
    mov r15, rax                ; save -errno: eprint_lit overwrites rax
    eprint_lit "connect to 127.0.0.1:47804: "
    mov rax, r15
    eprint_errno
    eprint_lit 10
    sys_exit 1
```
```text
connect to 127.0.0.1:47804: Connection refused
```
The program saves `rax` before [[eprint_lit]] and restores it for [[eprint_errno]], because printing overwrites `rax`. For a successful connection, see the example in [[sys_accept]].

## Notes
- **Port and IP in network byte order:** `dw htons(PORT)` and `dd INADDR_LOOPBACK`. Other IPs: 192.168.1.10 is `db 192, 168, 1, 10` (write the bytes in reading order).
- **Blocking connects can take long** against an unreachable host: over a minute before `-ETIMEDOUT`.
- **A failed connect leaves the socket unusable.** Close it and create a new one before retrying.
- There is no name lookup (DNS) at this level; you need the numeric address.

## Under the hood
```nasm
    ; sys_connect rbx, addr, 16  expands to:
    sys SYS_connect, rbx, addr, 16
```

## See also
- [[sys_socket]], [[sys_bind]]
- [[sys_send]], [[sys_recv]]
- [[sys_accept]]: the server side, with a full client/server example
- [[Socket Constants]]
