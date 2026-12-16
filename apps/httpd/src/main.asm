; main.asm - httpd: a small static-file web server, written in assembly
;
;   httpd [-p PORT] [-b ADDRESS] [-t SECONDS] [DIR]
;
;   -p PORT      port to listen on (default 8080; 0 = any free port, the
;                one chosen is printed)
;   -b ADDRESS   address to listen on (default 127.0.0.1, only this
;                machine; 0.0.0.0 = every interface)
;   -t SECONDS   a client must send a whole request within this time
;                (default 10), and a stalled send gives up after it
;   DIR          the directory to serve (default: the current one)
;
; One child process per connection (fork): a slow or stuck client never
; holds up the others, and whatever goes wrong in a child cannot take the
; server down. HTTP/1.0 and 1.1 with keep-alive; GET and HEAD.
; Built from main.asm (this: arguments, the accept loop) and serve.asm
; (one connection: requests, paths, files, directory listings).

%include "httpd.inc"
%include "args.inc"

section .data
root_fd:    dq -1                       ; the served directory, opened once
timeout_s:  dq 10
port:       dq 8080
bind_addr:  dq INADDR_LOOPBACK
dir:        dq dot

section .rodata
dot:        db ".", 0

section .bss
abuf:       resb 16
sigact:     resq 4                      ; struct sigaction: handler, flags,
                                        ; restorer, mask

section .text
global _start

; number_arg(i, max) -> rax = argv[i] as a number 0..max (exits if not)
proc number_arg, i, max
    uses rbx
    arg qword [i]
    .if rax == 0
        call usage
    .endif
    mov rbx, rax
    parse_udec rbx
    .if rdx == rbx || byte [rdx] != 0
        call usage
    .endif
    .if rax u> qword [max]
        call usage
    .endif
endproc

usage:
    fail "usage: httpd [-p PORT] [-b ADDRESS] [-t SECONDS] [DIR]"

; ignore(signal) - set a signal to SIG_IGN
proc ignore, sig
    mov qword [sigact], SIG_IGN
    sys SYS_rt_sigaction, qword [sig], sigact, 0, 8
endproc

_start:
    args_init
    ; ---- arguments ----
    mov r12, 1                          ; argv index
    .while 1
        arg r12
        .break rax == 0
        mov rbx, rax
        .if byte [rbx] == '-'
            .if byte [rbx + 2] != 0
                call usage
            .endif
            movzx eax, byte [rbx + 1]
            inc r12                     ; every option takes a value
            .if eax == 'p'
                invoke number_arg, r12, 65535
                mov [port], rax
            .elseif eax == 't'
                invoke number_arg, r12, 3600
                .if rax == 0
                    call usage
                .endif
                mov [timeout_s], rax
            .elseif eax == 'b'
                arg r12
                .if rax == 0
                    call usage
                .endif
                ip_parse rax
                .if rax < 0
                    fail "httpd: -b wants an IPv4 address like 0.0.0.0"
                .endif
                mov [bind_addr], rax
            .else
                call usage
            .endif
        .else
            mov [dir], rbx
        .endif
        inc r12
    .endw

    ; ---- the directory: opened once, every path is looked up beneath it ----
    sys_open qword [dir], O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0
    .if rax < 0
        mov rbx, rax
        eprint "httpd: %s: ", qword [dir]
        mov rax, rbx
        eprint_errno
        eprint_lit 10
        quit 1
    .endif
    mov [root_fd], rax

    ; ---- the listening socket ----
    tcp_listen qword [port], qword [bind_addr]
    or_die "httpd: listen"
    mov r13, rax                        ; r13 = listening socket
    sock_port r13
    mov r14, rax                        ; the real port (for -p 0)
    ip_format qword [bind_addr], abuf
    print "httpd: serving %s on http://%s:%d/\n", qword [dir], abuf, r14

    ; children are reaped by the kernel (SIGCHLD ignored); a client that
    ; disconnects early must not kill us with SIGPIPE
    invoke ignore, SIGCHLD
    invoke ignore, SIGPIPE

    ; ---- one child per connection ----
    .while 1
        tcp_accept r13
        .if rax < 0
            mov rbx, rax
            eprint_lit "httpd: accept: "
            mov rax, rbx
            eprint_errno
            eprint_lit 10
            sleep_ms 100                ; e.g. out of file descriptors
            .continue
        .endif
        mov rbx, rax                    ; client socket
        mov r12, rdx                    ; client address
        sys_fork
        .if rax == 0                    ; the child serves this client
            sys_close r13
            invoke serve_client, rbx, r12
            sys_exit 0
        .endif
        .if rax < 0
            eprint_lit "httpd: fork failed, connection dropped", 10
        .endif
        sys_close rbx                   ; the parent: the child owns it now
    .endw
