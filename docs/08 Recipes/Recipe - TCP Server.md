---
tags: [recipe, layer/syscalls, sockets]
---
# Recipe - TCP Server

**Goal:** a TCP server that accepts many clients at once, one child process per client, logs who connected, and cleans up finished children. No libc.

This recipe shows the system calls underneath (`struct sockaddr_in` by hand, `bind`, `listen`, `accept`). For everyday use, [[net.inc]] does the set-up in one macro each, looks up names, and adds timeouts and line reading: see [[Recipe - TCP Client and Server]].

## The program

Each client gets everything it sends back in upper case.

```nasm
; upper_server.asm - TCP server: sends back everything in upper case
;   upper_server [PORT]      default 8000; one forked child per client
%include "io.inc"

%define DEFAULT_PORT 8000
%define BUFSZ        4096

struc sockaddr_in               ; from <netinet/in.h>, 16 bytes
  .sin_family: resw 1           ; AF_INET
  .sin_port:   resw 1           ; port, network byte order (big-endian)
  .sin_addr:   resd 1           ; IPv4 address, network byte order
  .sin_zero:   resb 8
endstruc

section .data
listen_addr: istruc sockaddr_in
               at sockaddr_in.sin_family, dw AF_INET
               at sockaddr_in.sin_port,   dw htons(DEFAULT_PORT)
               at sockaddr_in.sin_addr,   dd INADDR_ANY   ; all interfaces
               at sockaddr_in.sin_zero,   dq 0
             iend
one:         dd 1               ; value for SO_REUSEADDR

section .bss
peer:        resb sockaddr_in_size  ; filled in by accept
peer_len:    resd 1                 ; in: size of peer, out: bytes used
buf:         resb BUFSZ

section .text
global _start
_start:
    ; ---- optional port argument ----
    mov r15, DEFAULT_PORT
    cmp qword [rsp], 2
    jb .socket
    mov rbx, [rsp + 16]                     ; argv[1]
    parse_udec rbx
    cmp rdx, rbx                            ; no digits?
    je .usage
    cmp byte [rdx], 0                       ; junk after the digits?
    jne .usage
    test rax, rax
    jz .usage
    cmp rax, 65535
    ja .usage
    mov r15, rax
    xchg al, ah                             ; to network byte order
    mov [listen_addr + sockaddr_in.sin_port], ax

    ; ---- socket, bind, listen ----
.socket:
    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov r12, rax                            ; r12 = listening socket
    sys_setsockopt r12, SOL_SOCKET, SO_REUSEADDR, one, 4
    or_die "setsockopt"
    sys_bind r12, listen_addr, sockaddr_in_size
    or_die "bind"
    sys_listen r12, 16
    or_die "listen"
    print_lit "listening on port "
    print_udec r15
    print_nl

    ; ---- accept loop (parent) ----
.accept:
.reap:                                      ; collect exited children
    sys_wait4 -1, 0, WNOHANG, 0             ; >0 = reaped one, 0/-ECHILD = none
    cmp rax, 0
    jg .reap
    mov dword [peer_len], sockaddr_in_size
    sys_accept r12, peer, peer_len
    cmp rax, -EINTR
    je .accept
    or_die "accept"
    mov r13, rax                            ; r13 = connected socket
    call log_peer
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    sys_close r13                           ; parent: the child has its own copy
    jmp .accept

    ; ---- child: serve one client, then exit ----
.child:
    sys_close r12                           ; child does not accept
.read:
    sys_read r13, buf, BUFSZ
    test rax, rax
    jle .bye                                ; 0 = client closed, <0 = error
    mov r14, rax                            ; r14 = bytes received
    xor ecx, ecx
.upcase:
    mov al, [buf + rcx]
    sub al, 'a'
    cmp al, 'z' - 'a'
    ja .keep                                ; not a lower-case letter
    sub byte [buf + rcx], 'a' - 'A'
.keep:
    inc rcx
    cmp rcx, r14
    jb .upcase
    lea rbx, [buf]                          ; write it all back
.write:
    sys_write r13, rbx, r14
    test rax, rax
    jle .bye
    add rbx, rax
    sub r14, rax
    jnz .write
    jmp .read
.bye:
    sys_close r13
    sys_exit 0

.usage:
    fail "usage: upper_server [PORT 1-65535]"

; log_peer - print "client A.B.C.D:PORT" from peer
log_peer:
    print_lit "client "
    xor ebx, ebx
.octet:
    movzx eax, byte [peer + sockaddr_in.sin_addr + rbx]
    print_udec rax
    inc ebx
    cmp ebx, 4
    je .port
    print_lit "."
    jmp .octet
.port:
    print_lit ":"
    movzx eax, word [peer + sockaddr_in.sin_port]
    xchg al, ah                             ; network -> host byte order
    print_udec rax
    print_nl
    ret
```

```sh
tools/nkbuild upper_server.asm && build/upper_server
```

Server terminal:

```text
$ build/upper_server
listening on port 8000
client 127.0.0.1:53270
client 127.0.0.1:53280
```

Client terminal (two connections):

```text
$ printf 'hello, server\nmixed Case 123\n' | nc -q1 127.0.0.1 8000
HELLO, SERVER
MIXED CASE 123
$ printf 'second client\n' | nc -q1 localhost 8000
SECOND CLIENT
```

Stop the server with Ctrl+C. A bad port:

```text
$ build/upper_server abc; echo "exit=$?"
usage: upper_server [PORT 1-65535]
exit=1
```

## Step by step

### 1. The address: `struct sockaddr_in`
A `struc` gives the fields names and NASM computes `sockaddr_in_size` (16). The instance `listen_addr` is filled in at assembly time with `istruc`/`at`. Port and address are big-endian ("network byte order"): `htons()` from [[syscalls.inc]] swaps a constant's bytes at assembly time, and `INADDR_ANY` (0) means "every interface of this machine". Use `INADDR_LOOPBACK` to accept only local connections. See [[Socket Constants]].

### 2. A port from the command line
[[parse_udec]] converts `argv[1]`; the checks reject no digits, trailing junk, 0 and values above 65535. At run time the byte swap is `xchg al, ah` on the 16-bit value, stored over the port field.

### 3. socket, setsockopt, bind, listen
- [[sys_socket]] `AF_INET, SOCK_STREAM, 0`: a TCP socket. The descriptor goes in `r12`.
- [[sys_setsockopt]] `r12, SOL_SOCKET, SO_REUSEADDR, one, 4`: allows binding the port again immediately after a restart. `one` is an `int` (4 bytes) holding 1.
- [[sys_bind]] `r12, listen_addr, sockaddr_in_size`: claim the port. A port below 1024 needs root; a port in use gives `-EADDRINUSE` ("Address already in use").
- [[sys_listen]] `r12, 16`: accept connections, with up to 16 waiting.

### 4. accept and the client's address
`peer_len` must hold the size of the `peer` buffer *before* each [[sys_accept]]; the kernel overwrites it with the size it used, so it is reset every time round the loop. On return, `rax` is a new socket connected to this client, and `peer` holds the client's address and port (network byte order). `log_peer` prints the four address bytes in memory order, which is the dotted order, and swaps the port bytes back.

`accept` can be interrupted by a signal and return `-EINTR` (for example `SIGCHLD` when a child exits, if a handler is installed); the loop retries instead of dying.

### 5. fork per client
[[sys_fork]] returns the child's pid in the parent and 0 in the child. Both now have both sockets:
- the **parent** closes the client socket (the child serves it) and goes back to `accept`;
- the **child** closes the listening socket, serves its client, closes the socket and exits with [[sys_exit]].

Forgetting the parent's [[sys_close]] leaks one descriptor per client, and the client never sees the connection end, because the parent's copy keeps it open.

### 6. Serving: read, transform, write all
[[sys_read]] returns the bytes received, 0 when the client closed its side, or `-errno`. The loop upper-cases bytes `a`..`z` with one unsigned compare: `sub al, 'a'` / `cmp al, 25` / `ja` is true for everything outside the range. [[sys_write]] may write less than asked to a socket, so it loops until everything is sent ([[Example - cat]] has the same loop).

### 7. Reaping children
An exited child stays a zombie until the parent collects its status. Before each `accept`, [[sys_wait4]] `-1, 0, WNOHANG, 0` collects one exited child (returns its pid), or returns 0 if children are still running, or `-ECHILD` if there are none; the loop repeats while it returns a pid. Because `accept` blocks, a finished child stays a zombie until the next client arrives. That is harmless; to reap immediately, set `SIGCHLD` to "ignore" with `rt_sigaction` (syscall 13 through [[sys]]), and the kernel then reaps children automatically.

## Variations

- **Send a greeting first:** [[sys_send]] `r13, msg, msg_len` right after `fork` in the child. [[sys_send]] and [[sys_recv]] are `sendto`/`recvfrom` with no address, and work like `write`/`read` on a connected socket.
- **Lines instead of chunks:** wrap the client socket in a reader (`reader_init rd, r13`) and use [[read_line]]: [[Recipe - Read a File Line by Line]].
- **Timeouts:** [[sys_poll]] the client socket with a timeout before each read, and close idle clients.
- **One process, many clients:** instead of `fork`, keep an array of `struct pollfd` (listening socket + clients) and call [[sys_poll]] on all of them; serve whichever is ready.
- **A client:** [[sys_socket]], then [[sys_connect]] `fd, addr, 16` with the server's address, then [[sys_send]] / [[sys_recv]].
- **UDP:** `SOCK_DGRAM`, [[sys_bind]], then [[sys_recvfrom]] with an address buffer and [[sys_sendto]] back to that address; no `listen`/`accept`.

## See also
- [[Recipe - TCP Client and Server]]: the same with [[net.inc]] (names, timeouts, lines)
- [[Example - echo_server]]
- [[Socket Constants]], [[Errno Values]]
- [[Recipe - Run Another Program]]: `fork`, `execve` and exit statuses
- [[Process and Signal Constants]]
