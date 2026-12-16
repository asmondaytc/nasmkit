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
