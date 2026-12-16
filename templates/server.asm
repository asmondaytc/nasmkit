; {{NAME}}.asm - a TCP server: worker threads take connections from a queue
;   {{NAME}} [-p PORT] [-j THREADS]   answers every line with it in capitals;
;   try it:  nc localhost 7000      (Ctrl+C stops the server)

%include "net.inc"
%include "file.inc"
%include "thread.inc"
%include "args.inc"
%include "opts.inc"
%include "str.inc"
%include "debug.inc"

%define LINE_MAX 4096

opts_begin options, "{{NAME}} [options]", "A line server: every line comes back in capitals."
  opts_operands 0, 0
  opt_number 'p', "port",    port, "PORT", "listen on PORT (default 7000)", 0, 65535
  opt_number 'j', "threads", nthreads, "N", "N worker threads (default 4)", 1, 64
opts_end

section .data
port:     dq 7000
nthreads: dq 4

section .bss
conns:    resb NkQueue_size             ; accepted sockets (fd + 1: never 0)
handles:  resq 64

section .text
global _start

; serve(fd) - one client: read lines, send each back in capitals
proc serve, fd
    uses rbx, r12
    local rd:NkReader_size, out:LINE_MAX + 1
    sock_timeout qword [fd], 60000      ; a silent client is dropped after 60 s
    lea rbx, [rd]
    reader_init rbx, qword [fd]
    .while 1
        read_line rbx                   ; rax = line, rdx = length
        .break rax <= 0                 ; the client closed, or an error
        .if rdx > LINE_MAX
            mov rdx, LINE_MAX
        .endif
        mov r12, rdx
        lea rdi, [out]
        mem_copy rdi, rax, r12
        lea rdi, [out]
        mov byte [rdi + r12], 0
        str_upper rdi
        lea rdi, [out]
        mov byte [rdi + r12], 10
        inc r12
        sock_send_all qword [fd], rdi, r12
        .break rax < 0
    .endw
    sys_close qword [fd]
endproc

; worker(arg) - a thread: serve connections from the queue, forever
proc worker, arg
    .while 1
        queue_pop conns                 ; waits for a connection
        .break zero                     ; (the queue never closes here)
        dec rax                         ; fd + 1 -> fd
        invoke serve, rax
        queue_done conns
    .endw
endproc

_start:
    args_init
    crash_report
    opts_parse options
    tcp_listen qword [port]
    or_die "{{NAME}}: listen"
    mov rbx, rax                        ; the listening socket
    sock_port rbx
    eprint "{{NAME}}: listening on port %d with %d threads\n", rax, qword [nthreads]
    queue_init conns
    xor r12d, r12d
    .while r12 < qword [nthreads]
        thread_start worker, 0
        or_die "{{NAME}}: thread"
        mov [handles + r12*8], rax
        inc r12
    .endw
    .while 1
        tcp_accept rbx
        .continue rax < 0               ; (a client that went away at once)
        inc rax                         ; store fd + 1: a queue item is never 0
        queue_push conns, rax
    .endw
