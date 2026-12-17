---
tags: [recipe, layer/net, sockets]
---
# Recipe - TCP Client and Server

**Goal:** a server and a client that talk a small line-based protocol over TCP, with [[net.inc]]: the client sends `12 + 30`, the server answers `42`. Names are looked up, slow or silent partners cannot hang either side, and a client that disappears cannot kill the server. No libc.

For the same server written with bare system calls (`sockaddr_in` by hand, `bind`, `listen`), see [[Recipe - TCP Server]].

## The program
One program, two roles: `calc_net server [PORT]` and `calc_net client HOST PORT`.

```nasm
; calc_net.asm - a line protocol over TCP: the client sends "12 + 30",
; the server answers "42". One program, two roles:
;   calc_net server [PORT]          default port 9000
;   calc_net client HOST PORT       sends each line of stdin, prints answers
%include "net.inc"
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size              ; lines from the socket
input:  resb NkReader_size              ; lines from stdin (client)
answer: resb 64
text:   resb 16

section .text
global _start

_start:
    args_init
    arg 1
    .if rax == 0
        call usage
    .endif
    mov rbx, rax
    str_eq rbx, "server"
    .if rax
        call server
    .endif
    str_eq rbx, "client"
    .if rax
        call client
    .endif
    call usage

usage:
    fail "usage: calc_net server [PORT] | calc_net client HOST PORT"

; port_arg(i, default) -> rax = argv[i] as a port number
proc port_arg, i, default
    uses rbx
    arg qword [i]
    .if rax == 0
        return qword [default]
    .endif
    mov rbx, rax
    parse_udec rbx
    .if rdx == rbx || byte [rdx] != 0 || rax == 0 || rax u> 65535
        call usage
    .endif
endproc

; ------------------------------------------------------------- server ---
server:
    invoke port_arg, 2, 9000
    mov r13, rax
    tcp_listen r13, INADDR_LOOPBACK
    or_die "tcp_listen"
    mov r12, rax
    print "calc server on 127.0.0.1:%d\n", r13
    ; ignore SIGCHLD: finished children disappear by themselves
    sub rsp, 32
    mov qword [rsp], SIG_IGN
    mov qword [rsp + 8], 0
    mov qword [rsp + 16], 0
    mov qword [rsp + 24], 0
    mov rsi, rsp
    sys SYS_rt_sigaction, SIGCHLD, rsi, 0, 8
    add rsp, 32
    .while 1
        tcp_accept r12
        .continue rax < 0
        mov rbx, rax
        ip_format rdx, text
        print "client from %s\n", text
        sys_fork
        .if rax == 0
            sys_close r12
            call serve_one              ; never returns
        .endif
        sys_close rbx
    .endw

; serve_one: answer lines on the socket in rbx until the client is done
serve_one:
    sock_timeout rbx, 30000             ; 30 s of silence: goodbye
    reader_init rd, rbx
    .while 1
        read_line rd                    ; rax = line, rdx = length
        .break rax <= 0                 ; closed, timed out or error
        .break rcx == 0                 ; no newline: cut off or over 64 KiB
        mov byte [rax + rdx], 0         ; a C string (the newline goes)
        mov r13, rax
        ; "A op B": parse_sdec, skip blanks, one operator, parse_sdec
        parse_sdec r13
        mov r14, rax                    ; A
        mov rsi, rdx
        .while byte [rsi] == ' '
            inc rsi
        .endw
        movzx r15d, byte [rsi]          ; the operator
        inc rsi
        .while byte [rsi] == ' '
            inc rsi
        .endw
        parse_sdec rsi
        .if r15 == '+'
            add r14, rax
        .elseif r15 == '-'
            sub r14, rax
        .elseif r15 == '*'
            imul r14, rax
        .else
            sock_send_all rbx, `unknown operator: use +, - or *\n`, 32
            .continue
        .endif
        sprint answer, 64, "%d\n", r14
        sock_send_all rbx, answer, rax
        .break rax < 0                  ; the client has gone
    .endw
    sys_close rbx
    sys_exit 0

; ------------------------------------------------------------- client ---
client:
    arg 2
    .if rax == 0
        call usage
    .endif
    mov r12, rax                        ; host
    invoke port_arg, 3, 0
    .if rax == 0
        call usage
    .endif
    tcp_connect r12, rax, 3000
    or_die "connect"
    mov rbx, rax
    reader_init input, STDIN
    reader_init rd, rbx
    .while 1
        read_line input                 ; a question from stdin
        .break rax <= 0
        sys_write rbx, rax, rdx         ; (short lines: one write is enough)
        sock_send_all rbx, `\n`, 1
        read_line rd                    ; its answer
        .break rax <= 0
        mov r13, rax
        mov r14, rdx
        print "= %S\n", r13, r14
    .endw
    sys_close rbx
    sys_exit 0
```

```text
$ calc_net server 9123 &
calc server on 127.0.0.1:9123
$ printf '12 + 30\n7 * -6\n100 - 1\n2 ^ 8\n' | calc_net client localhost 9123
client from 127.0.0.1
= 42
= -42
= 99
= unknown operator: use +, - or *
$ calc_net client localhost 9124
connect: Connection refused (errno 111)
```
(`client from ...` is the server's output, on the same terminal.) Try it by hand with `nc 127.0.0.1 9123` too: any program that sends lines is a client.

## How it works

### The server
- [[tcp_listen]] does socket, `SO_REUSEADDR`, bind and listen in one step; `INADDR_LOOPBACK` keeps the server private to this machine (use `INADDR_ANY`, the default, to serve the network).
- [[tcp_accept]] returns the client's socket in `rax` and its address in `rdx`, shown with [[ip_format]].
- **One child per client** with [[sys_fork]]: the parent goes straight back to `accept`, so a client that types slowly does not keep anyone else waiting. The child closes the listening socket, the parent closes the client socket: each keeps only what it uses.
- **SIGCHLD ignored** (`rt_sigaction` with `SIG_IGN`): the kernel then removes finished children itself, so no zombies pile up and no `wait` is needed.
- **Lines from the socket** with [[reader_init]] and [[read_line]] of [[file.inc]]: they only call `read`, so they work on a socket as on a file. [[sock_timeout]] first: without it, a client that connects and says nothing would keep its child waiting for ever; with it, `read_line` returns `-EAGAIN` after 30 s and the child ends.
- **Answers** with [[sock_send_all]]: it repeats partial sends, and a client that has gone away gives `-EPIPE` instead of the SIGPIPE signal that would end the program.

### The client
- [[tcp_connect]] takes a name or a numeric address: `localhost` is found in `/etc/hosts`, other names go to the DNS server ([[resolve]]). The third argument limits the wait to 3 s; a closed port fails at once with `ECONNREFUSED`.
- It reads stdin and the socket with two separate readers: every question is sent, then the answer line is read before the next question. That "one request, one answer" rhythm keeps both sides simple.

## Things to know about TCP
- **A stream, not messages.** One `send` of 100 bytes may arrive as 60 + 40, and two sends may arrive together in one `read`. That is why the protocol has an end marker (the newline) and both sides read with `read_line`, which collects bytes until the newline. With [[sock_recv]] you would collect them yourself.
- **0 means the other side closed.** [[read_line]] returns 0 at the end, [[sock_recv]] returns 0 bytes. A negative value is an error or a timeout.
- **Closing.** After the last answer, a server that may still have unread data from the client should `shutdown(SHUT_WR)` and read for a moment before `close`; otherwise the kernel may reset the connection and the client can lose the end of the answer ([[Application - httpd]] does this).
- **Time limits.** [[tcp_connect]] (connecting), [[sock_recv]] (one wait), [[sock_timeout]] (every read and write) each limit one step. A limit for a whole conversation needs your own deadline: [[time_mono]] before each step, or `alarm`.
- **Ports.** Below 1024 need root. Port 0 in [[tcp_listen]] picks a free one; [[sock_port]] tells you which (handy for tests).

## Variations
- **One client at a time:** drop the fork and call `serve_one`'s loop directly (returning instead of exiting). Fine for tools only you use.
- **A binary protocol:** [[sock_send_all]] with a length prefix, [[sock_recv]] in a loop until that many bytes are in.
- **Many thousands of clients:** non-blocking sockets and [[sys_epoll_wait]], one process, no fork.
- **Threads instead of processes:** the main thread accepts and puts each socket into a work queue ([[queue_push]]); a few worker threads take them ([[queue_pop]]) and serve them. `nknew server NAME` starts a program built this way ([[Starting a Program with nknew#server]]); [[Recipe - Use All CPU Cores]] explains the queue.

## See also
- [[net.inc]], [[Example - http_get]], [[Application - httpd]]
- [[Recipe - TCP Server]], [[Example - echo_server]]
- [[Recipe - Read a File Line by Line]]
