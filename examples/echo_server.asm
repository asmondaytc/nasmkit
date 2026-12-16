; echo_server.asm - TCP echo server on 127.0.0.1, one forked child per client.
;   echo_server [PORT]          default port 7777
;   try it:  nc 127.0.0.1 7777
; Shows: sockets (socket/setsockopt/bind/listen/accept), fork, wait4,
; parsing a number from argv, runtime byte swapping for the port.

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
