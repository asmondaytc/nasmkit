---
tags: [example, layer/net, sockets]
source: examples/http_get.asm
---
# Example - http_get

A tiny web client: it looks up a host name, connects, sends an HTTP GET request and prints the whole answer (status line, headers, empty line, body) to stdout. No libc: the name lookup, including DNS, is done by [[net.inc]] with system calls.

**Shows:** [[tcp_connect]] with a name and a timeout, [[sock_send_all]], [[sock_recv]] with a timeout in a loop until the server closes, building the request with [[sprint]], splitting `HOST:PORT` with [[str_chr]] and [[parse_udec]], telling "no such host" apart from other errors.

## Build and run

```sh
tools/nkbuild examples/http_get.asm
examples/build/http_get example.com                  # needs the internet
examples/build/http_get 127.0.0.1:8080 /index.html   # with apps/httpd running
```

Against [[Application - httpd]] serving a directory with one `index.html`:
```text
$ examples/build/http_get localhost:8080 /
HTTP/1.1 200 OK
Server: nasmkit-httpd
Content-Type: text/html; charset=utf-8
Content-Length: 45
Connection: close

<!DOCTYPE html>
<h1>Hello from assembly</h1>
```
The exit status is 0 for a `2xx` answer and 1 for anything else, so scripts can test it: `http_get host /page > page.html || echo failed`.

Errors:
```text
$ examples/build/http_get
usage: http_get HOST[:PORT] [PATH]
$ examples/build/http_get localhost:99999
http_get: bad port
$ examples/build/http_get 127.0.0.1:9 /
http_get: 127.0.0.1: Connection refused
$ examples/build/http_get nosuch.invalid
http_get: nosuch.invalid: no such host
```

## The source

```nasm
; http_get.asm - fetch a web page over plain HTTP and print the response
;   http_get HOST[:PORT] [PATH]       default port 80, default path /
;   try it:   http_get example.com
;             http_get 127.0.0.1:8080 /index.html    (with apps/httpd)
; Shows: net.inc - resolve a name, tcp_connect with a timeout,
; sock_send_all, sock_recv with a timeout; building a request with sprint.
; The whole response is printed: status line, headers, empty line, body.
; Exit status 0 when the status is 2xx, 1 otherwise or on any error.

%include "net.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

%define BUFSZ 65536

section .bss
host:    resb 256                       ; HOST without the :PORT
request: resb 4096
buf:     resb BUFSZ
status:  resq 1                         ; first digit of the status code

section .text
global _start

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: http_get HOST[:PORT] [PATH]"
    .endif
    ; ---- HOST[:PORT] ----
    str_copy host, rax, 256
    .if rax u>= 256
        fail "http_get: host name too long"
    .endif
    mov r13, 80                         ; r13 = port
    str_chr host, ':'
    .if rax != 0
        mov byte [rax], 0               ; cut the host name there
        lea rbx, [rax + 1]
        parse_udec rbx
        .if rdx == rbx || byte [rdx] != 0 || rax == 0 || rax u> 65535
            fail "http_get: bad port"
        .endif
        mov r13, rax
    .endif
    ; ---- PATH ----
    arg 2
    .if rax == 0
        lea rax, [.root]
    .endif
    mov r12, rax                        ; r12 = path
    ; ---- connect: a name is looked up first (hosts file, then DNS) ----
    tcp_connect host, r13, 5000         ; give up after 5 seconds
    .if rax < 0
        mov rbx, rax
        eprint "http_get: %s: ", host
        mov rax, rbx
        .if rax == -ENOENT
            eprint_lit "no such host", 10
        .else
            eprint_errno
            eprint_lit 10
        .endif
        quit 1
    .endif
    mov rbx, rax                        ; rbx = the socket
    ; ---- the request: HTTP/1.0, so the server closes when it is done ----
    sprint request, 4096, `GET %s HTTP/1.0\r\nHost: %s\r\nUser-Agent: nasmkit-http_get\r\nConnection: close\r\n\r\n`, r12, host
    .if rax u>= 4096
        fail "http_get: path too long"
    .endif
    sock_send_all rbx, request, rax
    or_die "http_get: send"
    ; ---- print everything until the server closes ----
    mov qword [status], 0
    .while 1
        sock_recv rbx, buf, BUFSZ, 10000    ; 10 s without data: give up
        .break rax == 0                     ; the server closed: done
        or_die "http_get: receive"
        mov r14, rax
        .if qword [status] == 0 && r14 u>= 10
            movzx eax, byte [buf + 9]       ; "HTTP/1.1 200": the '2'
            mov [status], rax
        .endif
        sys_write STDOUT, buf, r14
    .endw
    sys_close rbx
    .if qword [status] == '2'
        quit 0
    .endif
    quit 1

.root: db "/", 0
```

## Walkthrough

### HOST:PORT
The first argument is copied into `host` with [[str_copy]] (which reports a name that is too long), then [[str_chr]] looks for a `:`. If there is one, it is overwritten with a NUL, which ends the host name there, and the digits after it are the port. The checks after [[parse_udec]] catch "no digits" (`rdx == rbx`), junk after the digits, 0, and anything over 65535.

### Connecting
```nasm
    tcp_connect host, r13, 5000
```
[[tcp_connect]] calls [[resolve]] for the name: a numeric address is used as it is, `localhost` comes from `/etc/hosts`, anything else is asked from the DNS server in `/etc/resolv.conf`. Then it connects, waiting at most 5 seconds. A name that does not exist comes back as `-ENOENT`; the program says "no such host" for that one, because the standard text of `ENOENT` ("No such file or directory") would only confuse.

### The request
HTTP is text. A minimal request is a request line, a `Host` header (required by HTTP/1.1 servers that serve several sites on one address), and an empty line; every line ends with CR LF, written `\r\n` inside the backquoted format string. Asking for **HTTP/1.0** with `Connection: close` keeps the client simple: the server sends one answer and closes the connection, so "read until the connection closes" is the whole protocol. (An HTTP/1.1 client would have to read `Content-Length` or decode chunked transfer encoding to know where the answer ends.)

[[sock_send_all]] sends it; on a socket a single `write` may send only part of a long buffer.

### Reading the answer
```nasm
        sock_recv rbx, buf, BUFSZ, 10000
        .break rax == 0
        or_die "http_get: receive"
```
[[sock_recv]] returns what has arrived so far: a few bytes or 64 KiB, however the network delivered them. 0 means the server closed the connection: done. `-ETIMEDOUT` after 10 seconds of silence ends the program through [[or_die]]. The status digit is taken from the first block: `HTTP/1.1 200` has the `2` at offset 9.

The bytes are written to stdout as they come, so a big download never has to fit in memory: `http_get host /big.iso > big.iso` works (the headers are in the file too).

## Things to try
1. Print only the body: remember whether the empty line (`\r\n\r\n`) has been seen, and write only what comes after it.
2. Follow redirects: on `301` or `302`, find the `Location:` header and ask again.
3. Add `-I` for a `HEAD` request (headers only).
4. Measure the time to the first byte with [[time_mono]].
5. Time out the whole download, not just each wait: compute the time left before every [[sock_recv]].

## See also
- [[net.inc]], [[Recipe - TCP Client and Server]]
- [[Application - httpd]]: the server side
- [[Example - echo_server]]
