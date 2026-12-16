---
tags: [example, layer/syscalls, layer/io, sockets]
source: examples/echo_server.asm
---
# Example - echo_server

A TCP server on 127.0.0.1 that sends every byte it receives straight back. Each client gets its own child process made with `fork`, so several clients can talk to it at once. No libc.

**Shows:** a `sockaddr_in` built with `dw`/`dd`, [[sys_socket]], [[sys_setsockopt]], [[sys_bind]], [[sys_listen]], [[sys_accept]], [[sys_fork]], reaping children with [[sys_wait4]] and `WNOHANG`, parsing the port with [[parse_udec]], byte swapping with `xchg al, ah`, [[fail]].

## Build and run

```sh
tools/nkbuild examples/echo_server.asm
examples/build/echo_server            # port 7777
examples/build/echo_server 9000       # another port
```

`make run-echo_server` and F5 in Lite XL start it on port 7777. It runs until you stop it with Ctrl+C. From another terminal, connect with `nc 127.0.0.1 7777` and type lines.

```text
$ examples/build/echo_server
echo server listening on 127.0.0.1:7777
```
```text
$ printf 'hello\nsecond line\n' | nc -q1 127.0.0.1 7777
hello
second line
```

Errors:

```text
$ examples/build/echo_server 99999
usage: echo_server [PORT 1-65535]
$ examples/build/echo_server 7777      # while another copy is running
bind: Address already in use (errno 98)
```

## The source

```nasm
%include "io.inc"

%define DEFAULT_PORT 7777
%define BUFSZ        4096

section .data
addr:                           ; struct sockaddr_in (16 bytes)
    dw AF_INET                  ; sin_family
    dw htons(DEFAULT_PORT)      ; sin_port, network byte order
    dd INADDR_LOOPBACK          ; sin_addr
    dq 0                        ; padding
one: dd 1

section .bss
buf: resb BUFSZ

section .text
global _start

_start:
    mov r15, DEFAULT_PORT
    cmp qword [rsp], 2          ; argc >= 2 ?
    jb .port_ok
    mov rdi, [rsp + 16]         ; argv[1]
    parse_udec rdi
    cmp byte [rdx], 0           ; must be all digits
    jne .bad_port
    test rax, rax
    jz .bad_port
    cmp rax, 65535
    ja .bad_port
    mov r15, rax
    xchg al, ah                 ; htons at run time
    mov [addr + 2], ax
.port_ok:

    sys_socket AF_INET, SOCK_STREAM, 0
    or_die "socket"
    mov r12, rax                ; r12 = listening socket
    sys_setsockopt r12, SOL_SOCKET, SO_REUSEADDR, one, 4
    sys_bind r12, addr, 16
    or_die "bind"
    sys_listen r12, 16
    or_die "listen"

    print_lit "echo server listening on 127.0.0.1:"
    print_udec r15
    print_nl

.accept:
.reap:                          ; collect finished children (no zombies)
    sys_wait4 -1, 0, WNOHANG, 0
    cmp rax, 0
    jg .reap
    sys_accept r12, 0, 0
    jerr .accept_failed
    mov r13, rax                ; r13 = client socket
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    sys_close r13               ; parent: the child owns the client now
    jmp .accept

.accept_failed:
    push rax                    ; eprint_lit is a write syscall: it overwrites rax
    eprint_lit "accept: "
    pop rax
    eprint_errno
    eprint_lit 10
    jmp .accept

.child:
    sys_close r12
.echo:
    sys_read r13, buf, BUFSZ
    test rax, rax
    jle .bye                    ; 0 = client closed, <0 = error
    sys_write r13, buf, rax     ; (sockets: short writes are rare, ignored)
    jmp .echo
.bye:
    sys_close r13
    sys_exit 0

.bad_port:
    fail "usage: echo_server [PORT 1-65535]"
```

## Walkthrough

### The address structure
```nasm
addr:
    dw AF_INET
    dw htons(DEFAULT_PORT)
    dd INADDR_LOOPBACK
    dq 0
```
`bind` takes a `struct sockaddr_in`: a 2-byte family, a 2-byte port, a 4-byte IPv4 address and 8 bytes of padding, 16 bytes in all. The port and address must be in network byte order (big-endian). `htons()` is an assembly-time macro from [[syscalls.inc]] that swaps the two bytes of a constant; `INADDR_LOOPBACK` is 127.0.0.1 already in memory order. Use `INADDR_ANY` (0) to accept connections from other machines. See [[Socket Constants]].

### The port argument
```nasm
    mov rdi, [rsp + 16]         ; argv[1]
    parse_udec rdi
    cmp byte [rdx], 0
    jne .bad_port
```
`argv[1]` is at `rsp + 16` (after `argc` and `argv[0]`). [[parse_udec]] returns the value in `rax` and, in `rdx`, the address of the first byte that is not a digit. If that byte is not the terminating NUL, the argument had junk in it. An empty string also ends up at `.bad_port` because the value is 0.

`xchg al, ah` swaps the low two bytes of `rax`: the run-time version of `htons`. The result overwrites the port field at `addr + 2`.

### socket, setsockopt, bind, listen
- [[sys_socket]] `AF_INET, SOCK_STREAM, 0` makes a TCP socket and returns its descriptor.
- [[sys_setsockopt]] with `SO_REUSEADDR` lets the server bind the port again straight after a restart, instead of failing for a minute while old connections time out. `one` is the 4-byte `int` value 1; the last argument is its size.
- [[sys_bind]] attaches the address. This is where "Address already in use" shows up.
- [[sys_listen]] marks the socket as accepting connections, with a queue of 16 waiting clients.

Each result is checked with [[or_die]].

### The accept loop and reaping
```nasm
.reap:
    sys_wait4 -1, 0, WNOHANG, 0
    cmp rax, 0
    jg .reap
```
A child that has exited stays a "zombie" until its parent collects its status. [[sys_wait4]] with pid -1 and `WNOHANG` collects one finished child if there is one and returns its pid (> 0); it returns 0 when children are still running and `-ECHILD` when there are none, without waiting. The loop collects all of them before each `accept`. A finished child stays a zombie until the next client connects; [[Recipe - TCP Server]] discusses this.

[[sys_accept]] blocks until a client connects and returns a new socket for that client. The two zeros mean "do not tell me the client's address". On an error the server prints it and keeps going. Note the `push rax` / `pop rax` around [[eprint_lit]] in `.accept_failed`: `eprint_lit` is a `write` system call, so it replaces the `-errno` in `rax` with its own byte count, and [[eprint_errno]] would then describe the wrong error (an earlier version of this example had exactly that bug). [[Clobbered Registers]] lists what each macro destroys.

### fork
[[sys_fork]] returns twice: in the parent with the child's pid, in the child with 0. The parent closes its copy of the client socket (the child has its own) and goes back to `accept`. The child closes the listening socket, which it does not need.

### Echoing
The child reads up to 4096 bytes with [[sys_read]] and writes the same number of bytes back with [[sys_write]]. `sys_write r13, buf, rax` uses `rax` (the byte count) as an argument: safe, because macro arguments are pushed before any register is loaded ([[How Macro Arguments Are Passed]]). A return of 0 means the client closed the connection; the child closes the socket and exits.

### Usage error
[[fail]] prints the message to stderr and exits with status 1.

## Things to try

1. Log each client's address. Pass a buffer and a length variable to `accept` (`sys_accept r12, peer, peer_len`) and print the four address bytes. [[Recipe - TCP Server]] does this.
2. Make it listen on all interfaces with `INADDR_ANY`, then connect from another machine.
3. Send a greeting with [[sys_send]] as soon as a client connects.
4. Remove the reaping loop, connect a few times, and look at `ps -o pid,stat,comm --ppid <server pid>`: the `Z` entries are zombies.
5. Write a client: [[sys_socket]], then [[sys_connect]] to the same address, [[sys_send]] a line and [[sys_recv]] the answer.

## See also
- [[net.inc]], [[Example - http_get]], [[Application - httpd]]
- [[Recipe - TCP Server]]
- [[Recipe - Run Another Program]]: more on `fork` and `wait4`
- [[Process and Signal Constants]]
- [[Linux System Calls]]
