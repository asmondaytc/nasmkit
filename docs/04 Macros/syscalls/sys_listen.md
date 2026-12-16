---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_listen

Mark a bound TCP socket as a server socket that accepts incoming connections.

**Syscall:** number 50 (`SYS_listen`) · `man 2 listen` · `int listen(int sockfd, int backlog);`

## Syntax
```nasm
sys_listen FD, BACKLOG
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a `SOCK_STREAM` socket, normally bound with [[sys_bind]] | register, `qword [mem]` |
| `BACKLOG` | how many fully connected clients may wait for [[sys_accept]]; 16–128 is typical | immediate |

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EADDRINUSE` (98, another socket is already listening on the port), `-EOPNOTSUPP` (95, not a stream socket, such as UDP), `-EBADF` (9), `-ENOTSOCK` (88). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
The standard server setup sequence:

```nasm
%include "io.inc"

%define PORT 47802

section .data
addr: dw AF_INET, htons(PORT)
      dd INADDR_ANY
      dq 0
one:  dd 1

section .text
global _start
_start:
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov rbx, rax
    sys_setsockopt rbx, SOL_SOCKET, SO_REUSEADDR, one, 4
    sys_bind rbx, addr, 16
    or_die "bind"
    sys_listen rbx, 16          ; queue up to 16 pending connections
    or_die "listen"
    print_lit "listening on port 47802", 10
    sys_exit 0
```
```text
listening on port 47802
```

## Notes
- **The order is socket, setsockopt, bind, listen, then accept** in a loop.
- From `listen` on, the kernel completes TCP handshakes by itself and queues the connections; [[sys_accept]] takes them off the queue. A client's [[sys_connect]] succeeds even before the server calls accept.
- The backlog is capped by `/proc/sys/net/core/somaxconn` (4096 on current kernels). When the queue is full, new clients wait or time out.
- If you listen without binding, the kernel picks a random port.

## Under the hood
```nasm
    ; sys_listen rbx, 16  expands to:
    sys SYS_listen, rbx, 16
```

## See also
- [[sys_socket]], [[sys_bind]], [[sys_accept]]
- [[sys_setsockopt]]
- [[Recipe - TCP Server]], [[Example - echo_server]]
