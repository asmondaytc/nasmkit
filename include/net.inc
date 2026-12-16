; =============================================================================
;  net.inc - TCP networking: addresses, names, clients, servers     (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, system calls only (no libc): works in _start
;  programs and in main programs. IPv4 only. Macros clobber rax, rcx, rdx,
;  rsi, rdi, r8-r11. Errors come back as -errno in rax (check with jerr).
;
;  An IPv4 address is a dword in network byte order, as it sits in memory
;  in a sockaddr_in: 127.0.0.1 is 0x0100007F (= INADDR_LOOPBACK).
;
;  Addresses and names
;    ip_parse STR             rax = address of "a.b.c.d", or -EINVAL
;    ip_format ADDR, BUF      "a.b.c.d" + NUL into BUF (16 bytes are always
;                             enough); rax = length
;    resolve NAME             rax = address, or -errno:
;                               a numeric address is parsed directly; then
;                               /etc/hosts (or the file in $NK_HOSTS); then a
;                               DNS query (A record) to the first IPv4
;                               nameserver of /etc/resolv.conf (or of the file
;                               in $NK_RESOLV_CONF). -ENOENT: no such name,
;                               -ETIMEDOUT: no answer, -EIO: server failure
;                               or broken reply, -EINVAL: not a valid name.
;                               The $NK_* variables need args_init.
;  Clients
;    tcp_connect HOST, PORT [, TIMEOUT_MS]
;                             rax = connected socket, or -errno
;                             (HOST is a name or "a.b.c.d"; default timeout
;                             10000 ms; -ETIMEDOUT if it runs out)
;  Servers
;    tcp_listen PORT [, ADDR] rax = listening socket (SO_REUSEADDR, backlog
;                             128), or -errno. ADDR defaults to INADDR_ANY;
;                             PORT 0 lets the kernel choose (see sock_port)
;    tcp_accept FD            rax = client socket, or -errno; rdx = the
;                             client's address, rcx = its port
;    sock_port FD             rax = the local port of a socket, or -errno
;  Sending and receiving
;    sock_send_all FD, BUF, LEN
;                             send all LEN bytes (repeats partial sends; a
;                             closed peer gives -EPIPE, never SIGPIPE);
;                             rax = LEN or -errno
;    sock_recv FD, BUF, SIZE [, TIMEOUT_MS]
;                             rax = bytes received (0: the peer closed),
;                             -ETIMEDOUT, or -errno. Default timeout -1:
;                             wait as long as it takes
;    sock_timeout FD, MS      every later read/write on FD gives up after MS
;                             milliseconds with -EAGAIN (0 = never); also
;                             makes read_line (file.inc) on a socket time out
;  Lines from a socket: reader_init / read_line of file.inc work on a socket
;  (they only call read). All new sockets are close-on-exec.
; =============================================================================

%ifndef NASMKIT_NET_INC
%define NASMKIT_NET_INC

%include "syscalls.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...
%include "proc.inc"              ; proc, .if, .while ... come along

; numbers the net layer uses that syscalls.inc does not (yet) define
%ifndef SYS_rt_sigaction
%define SYS_rt_sigaction   13
%endif
%ifndef SYS_sendfile
%define SYS_sendfile       40
%endif
%ifndef SYS_shutdown
%define SYS_shutdown       48
%endif
%ifndef SYS_getsockname
%define SYS_getsockname    51
%endif
%ifndef SYS_getpeername
%define SYS_getpeername    52
%endif
%ifndef SYS_accept4
%define SYS_accept4       288
%endif
%ifndef SYS_openat2
%define SYS_openat2       437
%endif
%ifndef SOCK_NONBLOCK
%define SOCK_NONBLOCK   0x800
%endif
%ifndef SOCK_CLOEXEC
%define SOCK_CLOEXEC  0x80000
%endif
%ifndef SO_ERROR
%define SO_ERROR            4
%endif
%ifndef SO_RCVTIMEO
%define SO_RCVTIMEO        20
%endif
%ifndef SO_SNDTIMEO
%define SO_SNDTIMEO        21
%endif
%ifndef MSG_NOSIGNAL
%define MSG_NOSIGNAL   0x4000
%endif
%ifndef SHUT_WR
%define SHUT_WR             1
%endif
%ifndef POLLERR
%define POLLERR        0x0008
%endif
%ifndef POLLHUP
%define POLLHUP        0x0010
%endif
%ifndef SIGPIPE
%define SIGPIPE            13
%endif
%ifndef SIG_IGN
%define SIG_IGN             1
%endif
%ifndef SOCKADDR_IN_SIZE
%define SOCKADDR_IN_SIZE   16  ; sizeof(struct sockaddr_in)
%endif
%define NK_CONNECT_TIMEOUT 10000

%ifndef NASMKIT_BUILDING_LIB
extern nk_ip_parse, nk_ip_format, nk_resolve, nk_tcp_connect
extern nk_tcp_listen, nk_tcp_accept, nk_sock_port, nk_sock_send_all
extern nk_sock_recv, nk_sock_timeout
%endif

%macro ip_parse 1.nolist
  __nk_load_c %1
  call nk_ip_parse
%endmacro
%macro ip_format 2.nolist
  __nk_load_c %1, %2
  call nk_ip_format
%endmacro
%macro resolve 1.nolist
  __nk_load_c %1
  call nk_resolve
%endmacro
%macro tcp_connect 2-3.nolist NK_CONNECT_TIMEOUT
  __nk_load_c %1, %2, %3
  call nk_tcp_connect
%endmacro
%macro tcp_listen 1-2.nolist INADDR_ANY
  __nk_load_c %1, %2
  call nk_tcp_listen
%endmacro
%macro tcp_accept 1.nolist
  __nk_load_c %1
  call nk_tcp_accept
%endmacro
%macro sock_port 1.nolist
  __nk_load_c %1
  call nk_sock_port
%endmacro
%macro sock_send_all 3.nolist
  __nk_load_c %1, %2, %3
  call nk_sock_send_all
%endmacro
%macro sock_recv 3-4.nolist -1
  __nk_load_c %1, %2, %3, %4
  call nk_sock_recv
%endmacro
%macro sock_timeout 2.nolist
  __nk_load_c %1, %2
  call nk_sock_timeout
%endmacro

%endif ; NASMKIT_NET_INC
