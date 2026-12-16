; main.asm - httpd: a small static-file web server, written in assembly
;
;   httpd [options] [DIR]       (httpd -h lists the options)
;
;   -c, --config FILE    settings from FILE (see httpd.ini.example); the
;                        options given on the command line win
;   -p, --port PORT      port to listen on (default 8080; 0 = any free port,
;                        the one chosen is printed)
;   -b, --bind ADDRESS   address to listen on (default 127.0.0.1, only this
;                        machine; 0.0.0.0 = every interface)
;   -t, --timeout SECONDS   a client must send a whole request within this
;                        time (default 10), and a stalled send gives up
;   --no-listing         a directory without index.html is 403, not a list
;   -l, --log FILE       append the log to FILE (default: standard output)
;   -q, --quiet          no log
;   DIR                  the directory to serve (default: the current one)
;
; One child process per connection (fork): a slow or stuck client never
; holds up the others, and whatever goes wrong in a child cannot take the
; server down. HTTP/1.0 and 1.1 with keep-alive; GET and HEAD.
; Built from main.asm (this: settings, the accept loop) and serve.asm
; (one connection: requests, paths, files, directory listings).

%include "httpd.inc"
%include "args.inc"
%include "opts.inc"
%include "ini.inc"

opts_begin options, "httpd [options] [DIR]", "Serve the files of DIR (default: the current directory) over HTTP."
  opts_operands 0, 1
  opt_string 'c', "config",     cfg_path,    "FILE",    `read settings from FILE (see httpd.ini.example);\nthe options given here win`
  opt_number 'p', "port",       cli_port,    "PORT",    `port to listen on (default 8080; 0: any free port,\nthe one chosen is printed)`, 0, 65535
  opt_call   'b', "bind",       set_bind,    "ADDRESS", `address to listen on (default 127.0.0.1, this machine\nonly; 0.0.0.0: every interface)`
  opt_number 't', "timeout",    cli_timeout, "SECONDS", `a client must send its whole request within this time\n(default 10); a stalled send gives up after it`, 1, 3600
  opt_flag   0,   "no-listing", cli_nolist,  "a directory without index.html is 403, not a listing"
  opt_string 'l', "log",        cli_log,     "FILE",    "append the log to FILE (default: standard output)"
  opt_flag   'q', "quiet",      cli_quiet,   "no log"
opts_end

section .data
root_fd:    dq -1                       ; the served directory, opened once
timeout_s:  dq 10
port:       dq 8080
bind_addr:  dq INADDR_LOOPBACK
dir:        dq dot
listing_on: dq 1
log_fd:     dq STDOUT                   ; -1: no log
log_path:   dq 0                        ; a log file (0: standard output)
cli_port:   dq -1                       ; -1: not given on the command line
cli_timeout: dq -1
cli_bind:   dq -1

section .rodata
dot:        db ".", 0
empty:      db 0

section .bss
abuf:       resb 16
sigact:     resq 4                      ; struct sigaction: handler, flags,
                                        ; restorer, mask
cfg_path:   resq 1                      ; -c FILE
cli_dir:    resq 1                      ; DIR
cli_log:    resq 1                      ; -l FILE
cli_nolist: resq 1
cli_quiet:  resq 1
cur_line:   resq 1                      ; the config line being read
cur_key:    resq 1
cur_val:    resq 1
rootbuf:    resb NkBuf_size             ; root = relative: joined to the
                                        ; config file's directory
section .text
global _start

; set_bind(text) -> rax = 0, or why it is not an address (for -b)
proc set_bind, s
    ip_parse qword [s]
    .if rax < 0
        return .bad
    .endif
    mov [cli_bind], rax
    return 0
[section .rodata]
.bad: db "not an IPv4 address like 0.0.0.0", 0
__SECT__
endproc

; ignore(signal) - set a signal to SIG_IGN
proc ignore, sig
    mov qword [sigact], SIG_IGN
    sys SYS_rt_sigaction, qword [sig], sigact, 0, 8
endproc

; =============================================================================
;  The configuration file (-c FILE)
; =============================================================================

; bad_value(want) - "httpd: FILE:LINE: KEY: bad value "V" (want ...)", exit 2
proc bad_value, want
    eprint `httpd: %s:%d: %s: bad value "%s" (want %s)\n`, qword [cfg_path], qword [cur_line], qword [cur_key], qword [cur_val], qword [want]
    quit 2
endproc

; number_value(max) -> rax = the current value as a number 0..max, or -1
proc number_value, max
    uses rbx
    mov rbx, [cur_val]
    parse_udec rbx
    .if rdx == rbx || byte [rdx] != 0
        return -1
    .endif
    .if rax u> qword [max]
        return -1
    .endif
endproc

; set_root() - root = the current value; a relative one is relative to the
;   directory of the configuration file
proc set_root
    uses rbx, r12
    mov rbx, [cur_val]
    .if byte [rbx] == 0
        invoke bad_value, .what
    .endif
    mov [dir], rbx
    .if byte [rbx] == '/'
        return
    .endif
    ; the last '/' of the file name: none -> the current directory
    mov r12, [cfg_path]
    xor edx, edx
    mov rsi, r12
    .while byte [rsi]
        .if byte [rsi] == '/'
            mov rdx, rsi
        .endif
        inc rsi
    .endw
    .if rdx == 0
        return
    .endif
    sub rdx, r12
    inc rdx                             ; with the '/'
    buf_add rootbuf, r12, rdx
    buf_str rootbuf, rbx
    buf_cstr rootbuf
    mov [dir], rax
[section .rodata]
.what: db "a directory", 0
__SECT__
endproc

; load_config() - read cfg_path; every key sets the variable it names
proc load_config
    uses rbx, r12, r13, r14, r15
    ini_load qword [cfg_path]
    .if rax < 0
        .if rax == -EINVAL
            mov rbx, rdx
            eprint `httpd: %s:%d: not a setting (want key = value)\n`, qword [cfg_path], rbx
            quit 2
        .endif
        mov rbx, rax
        eprint "httpd: %s: ", qword [cfg_path]
        mov rax, rbx
        eprint_errno
        eprint_lit 10
        quit 2
    .endif
    mov rbx, rax                        ; the handle (kept: root points into it)
    xor r12d, r12d
    .while 1
        ini_at rbx, r12
        .break rax == 0
        mov r15, rax                    ; section
        mov r13, rdx                    ; key
        mov r14, rcx                    ; value
        mov [cur_line], r8
        mov [cur_key], rdx
        mov [cur_val], rcx
        inc r12
        .if byte [r15] != 0             ; this file has no sections
            eprint `httpd: %s:%d: warning: unknown key "%s" in [%s] (ignored)\n`, qword [cfg_path], qword [cur_line], r13, r15
            .continue
        .endif
        str_eq r13, "port"
        .if rax
            invoke number_value, 65535
            .if rax < 0
                invoke bad_value, .w_port
            .endif
            mov [port], rax
            .continue
        .endif
        str_eq r13, "timeout"
        .if rax
            invoke number_value, 3600
            .if rax <= 0
                invoke bad_value, .w_timeout
            .endif
            mov [timeout_s], rax
            .continue
        .endif
        str_eq r13, "bind"
        .if rax
            ip_parse r14
            .if rax < 0
                invoke bad_value, .w_bind
            .endif
            mov [bind_addr], rax
            .continue
        .endif
        str_eq r13, "root"
        .if rax
            call set_root
            .continue
        .endif
        str_eq r13, "listing"
        .if rax
            ini_get_bool rbx, empty, r13, -1  ; yes/true/on/1, no/false/off/0
            .if rax < 0
                invoke bad_value, .w_bool
            .endif
            mov [listing_on], rax
            .continue
        .endif
        str_eq r13, "log"
        .if rax
            .if byte [r14] == 0
                invoke bad_value, .w_log
            .endif
            ini_get_bool rbx, empty, r13, -1
            .if rax == 1
                mov qword [log_fd], STDOUT
                mov qword [log_path], 0
            .elseif rax == 0
                mov qword [log_fd], -1
            .else
                mov qword [log_fd], STDOUT
                mov [log_path], r14
            .endif
            .continue
        .endif
        eprint `httpd: %s:%d: warning: unknown key "%s" (ignored)\n`, qword [cfg_path], qword [cur_line], r13
    .endw
[section .rodata]
.w_port:    db "a port number, 0-65535", 0
.w_timeout: db "seconds, 1-3600", 0
.w_bind:    db "an IPv4 address like 0.0.0.0", 0
.w_bool:    db "yes or no", 0
.w_log:     db "yes, no or a file name", 0
__SECT__
endproc

; =============================================================================
_start:
    args_init
    ; ---- settings: the defaults, then the file, then the command line ----
    opts_parse options                  ; rax = operands (0 or 1), rdx = them
    .if rax != 0
        mov rax, [rdx]
        mov [cli_dir], rax
    .endif
    .if qword [cfg_path] != 0
        call load_config
    .endif
    .if qword [cli_dir] != 0            ; DIR wins over root = in the file
        mov rax, [cli_dir]
        mov [dir], rax
    .endif
    .if qword [cli_port] != -1
        mov rax, [cli_port]
        mov [port], rax
    .endif
    .if qword [cli_timeout] != -1
        mov rax, [cli_timeout]
        mov [timeout_s], rax
    .endif
    .if qword [cli_bind] != -1
        mov rax, [cli_bind]
        mov [bind_addr], rax
    .endif
    .if qword [cli_nolist] != 0
        mov qword [listing_on], 0
    .endif
    .if qword [cli_log] != 0
        mov qword [log_fd], STDOUT
        mov rax, [cli_log]
        mov [log_path], rax
    .elseif qword [cli_quiet] != 0
        mov qword [log_fd], -1
    .endif
    ; ---- the log file: opened once, every child appends to it ----
    .if qword [log_fd] != -1 && qword [log_path] != 0
        sys_open qword [log_path], O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0o644
        .if rax < 0
            mov rbx, rax
            eprint "httpd: %s: ", qword [log_path]
            mov rax, rbx
            eprint_errno
            eprint_lit 10
            quit 1
        .endif
        mov [log_fd], rax
    .endif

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
