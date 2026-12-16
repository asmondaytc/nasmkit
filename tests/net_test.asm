; net_test.asm - drives net.inc for tests/checks/net.sh
;   net_test ip                 one address per stdin line -> "ok HEX a.b.c.d"
;                               or "bad"
;   net_test resolve NAME...    "NAME a.b.c.d" or "NAME error N"
;   net_test connect HOST PORT MS   "fd" or "error N" (+ elapsed ms)
;   net_test loop               a client and a server on 127.0.0.1 in one
;                               process (fork): accept, peer address, lines,
;                               send_all of 4 MiB, timeouts
%include "net.inc"
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "time.inc"

%define BIG (4 * 1024 * 1024)

section .bss
rd:     resb NkReader_size
abuf:   resb 16
buf:    resb 65536
big:    resb BIG

section .text
global _start

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: net_test ip|resolve|connect|loop ..."
    .endif
    mov rbx, rax
    str_eq rbx, "ip"
    .if rax
        call mode_ip
    .endif
    str_eq rbx, "resolve"
    .if rax
        call mode_resolve
    .endif
    str_eq rbx, "connect"
    .if rax
        call mode_connect
    .endif
    str_eq rbx, "loop"
    .if rax
        call mode_loop
    .endif
    fail "unknown mode"

; ---------------------------------------------------------------- ip ---
mode_ip:
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax <= 0
        mov byte [rax + rdx], 0         ; the newline becomes the end
        ip_parse rax
        .if rax < 0
            print "bad\n"
            .continue
        .endif
        mov r12, rax
        ip_format r12, abuf
        print "ok %08x %s %d\n", r12, abuf, rax
    .endw
    quit 0

; ----------------------------------------------------------- resolve ---
mode_resolve:
    mov r12, 2
    .while 1
        arg r12
        .break rax == 0
        mov r13, rax
        resolve r13
        .if rax < 0
            neg rax
            print "%s error %d\n", r13, rax
        .else
            ip_format rax, abuf
            print "%s %s\n", r13, abuf
        .endif
        inc r12
    .endw
    quit 0

; ----------------------------------------------------------- connect ---
mode_connect:
    arg 3
    parse_udec rax
    mov r13, rax                        ; port
    arg 4
    parse_udec rax
    mov r14, rax                        ; timeout
    time_mono
    mov r15, rax
    arg 2
    tcp_connect rax, r13, r14
    mov rbx, rax
    time_mono
    sub rax, r15
    xor edx, edx
    mov ecx, 1000000
    div rcx
    mov r15, rax                        ; elapsed ms
    .if rbx < 0
        neg rbx
        print "error %d ms %d\n", rbx, r15
    .else
        print "connected ms %d\n", r15
    .endif
    quit 0

; -------------------------------------------------------------- loop ---
mode_loop:
    tcp_listen 0, INADDR_LOOPBACK
    or_die "tcp_listen"
    mov r12, rax                        ; listening socket
    sock_port r12
    or_die "sock_port"
    mov r13, rax                        ; its port
    .if r13 != 0
        print "listen: got a port\n"
    .endif
    sys_fork
    or_die "fork"
    .if rax == 0
        call client                     ; never returns
    .endif
    tcp_accept r12
    or_die "tcp_accept"
    mov rbx, rax                        ; the client socket
    mov r14, rcx                        ; peer port
    ip_format rdx, abuf
    print "accept: peer %s\n", abuf
    .if r14 != 0 && r14 != r13
        print "accept: peer port is set\n"
    .endif
    ; two lines through read_line on the socket
    reader_init rd, rbx
    read_line rd
    print "line 1: %S\n", rax, rdx
    read_line rd
    print "line 2: %S\n", rax, rdx
    ; the client now sends nothing for a while: a 200 ms recv times out
    sock_recv rbx, buf, 100, 200
    neg rax
    print "sock_recv with nothing to read: error %d (ETIMEDOUT = 110)\n", rax
    ; tell the client to send the big block, then count it
    sock_send_all rbx, "go", 2
    xor r15d, r15d                      ; bytes received
    xor r14d, r14d                      ; a running checksum
    .while 1
        sock_recv rbx, buf, 65536, 5000
        .break rax <= 0
        xor ecx, ecx
        .while rcx < rax
            movzx edx, byte [buf + rcx]
            add r14, rdx
            inc rcx
        .endw
        add r15, rax
    .endw
    print "received %d bytes, checksum %d\n", r15, r14
    ; the client has closed: sending now fails without killing us
    sleep_ms 100
    sock_send_all rbx, buf, 65536
    sock_send_all rbx, buf, 65536
    .if rax == -EPIPE || rax == -ECONNRESET
        print "send to a closed peer: EPIPE or ECONNRESET, no SIGPIPE\n"
    .else
        print "send to a closed peer: %d\n", rax
    .endif
    sys_close rbx
    sys_wait 0
    quit 0

client:
    sys_close r12
    tcp_connect "127.0.0.1", r13, 2000
    or_die "tcp_connect"
    mov rbx, rax
    sock_send_all rbx, `hello\r\nworld\n`, 13
    sock_recv rbx, buf, 2                ; wait for "go"
    ; 4 MiB of a known pattern
    xor ecx, ecx
    .while rcx < BIG
        mov eax, ecx
        shr eax, 3
        xor eax, ecx
        mov [big + rcx], al
        inc rcx
    .endw
    sock_send_all rbx, big, BIG
    .if rax != BIG
        print "client: send_all returned %d\n", rax
    .endif
    sys_close rbx
    sys_exit 0
