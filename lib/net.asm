; =============================================================================
;  lib/net.asm - TCP networking for net.inc                          (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi, rdx, rcx; results rax (+ rdx, rcx);
;  rbx, rbp, r12-r15 preserved. Only system calls: works with or without
;  libc. IPv4 addresses are dwords in network byte order.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "net.inc"

extern nk_read_file, nk_free_file, nk_getenv, nk_strlen

%define DNS_PORT        53
%define DNS_MAX       512               ; classic UDP message size
%define NAME_MAX_LEN  253               ; longest DNS name, without the final dot
%define DEF_TIMEOUT  3000               ; ms per DNS attempt
%define DEF_ATTEMPTS    2               ; first try + one retry

section .rodata
hosts_path:     db "/etc/hosts", 0
resolv_path:    db "/etc/resolv.conf", 0
env_hosts:      db "NK_HOSTS", 0
env_resolv:     db "NK_RESOLV_CONF", 0
kw_nameserver:  db "nameserver"
kw_nameserver_len equ $ - kw_nameserver
kw_options:     db "options"
kw_options_len  equ $ - kw_options
kw_timeout:     db "timeout:"
kw_timeout_len  equ $ - kw_timeout
kw_attempts:    db "attempts:"
kw_attempts_len equ $ - kw_attempts

section .text
global nk_ip_parse, nk_ip_format, nk_resolve, nk_tcp_connect
global nk_tcp_listen, nk_tcp_accept, nk_sock_port, nk_sock_send_all
global nk_sock_recv, nk_sock_timeout

; =============================================================================
;  Addresses
; =============================================================================

; -----------------------------------------------------------------------------
; nk_ip_parse(str) -> rax = IPv4 address (network order) or -EINVAL
;   Exactly four decimal parts 0-255 separated by dots, nothing else; no
;   leading zeros ("010" is refused, as Python's ipaddress does, because
;   other tools read it as octal).
; -----------------------------------------------------------------------------
nk_ip_parse:
    xor r8d, r8d                        ; the address so far
    xor ecx, ecx                        ; shift for this part: 0, 8, 16, 24
.part:
    xor edx, edx                        ; value of this part
    xor r9d, r9d                        ; digits in this part
.digit:
    movzx eax, byte [rdi]
    sub eax, '0'
    cmp eax, 9
    ja .part_end
    test r9d, r9d
    jz .first
    test edx, edx                       ; a digit after a leading 0
    jz .bad
.first:
    imul edx, edx, 10
    add edx, eax
    inc r9d
    cmp r9d, 3
    ja .bad
    inc rdi
    jmp .digit
.part_end:
    test r9d, r9d
    jz .bad
    cmp edx, 255
    ja .bad
    shl edx, cl
    or r8d, edx
    add ecx, 8
    cmp ecx, 32
    je .last
    cmp byte [rdi], '.'
    jne .bad
    inc rdi
    jmp .part
.last:
    cmp byte [rdi], 0
    jne .bad
    mov eax, r8d
    ret
.bad:
    mov rax, -EINVAL
    ret

; -----------------------------------------------------------------------------
; nk_ip_format(addr, buf) -> rax = length of "a.b.c.d" written to buf (+NUL)
; -----------------------------------------------------------------------------
nk_ip_format:
    mov r8, rsi                         ; start of buf
    mov ecx, 4
.octet:
    movzx eax, dil
    shr edi, 8
    cmp eax, 100
    jb .two
    xor edx, edx
    mov r9d, 100
    div r9d
    add al, '0'
    mov [rsi], al
    inc rsi
    mov eax, edx
    mov r10b, 1                         ; hundreds written: keep a 0 ten
    jmp .tens
.two:
    xor r10d, r10d
.tens:
    xor edx, edx
    mov r9d, 10
    div r9d
    test r10b, r10b
    jnz .put_tens
    test eax, eax
    jz .ones
.put_tens:
    add al, '0'
    mov [rsi], al
    inc rsi
.ones:
    add dl, '0'
    mov [rsi], dl
    inc rsi
    dec ecx
    jz .done
    mov byte [rsi], '.'
    inc rsi
    jmp .octet
.done:
    mov byte [rsi], 0
    mov rax, rsi
    sub rax, r8
    ret

; =============================================================================
;  Names
; =============================================================================

; lower(al) -> al in lower case (ASCII letters only)
%macro __lower_al 0
    lea r11d, [rax - 'A']
    cmp r11b, 25
    ja %%keep
    or al, 0x20
%%keep:
%endmacro

; is_blank: ZF=1 if byte al is a space or a tab
%macro __is_blank 0
    cmp al, ' '
    je %%yes
    cmp al, 9
%%yes:
%endmacro

; -----------------------------------------------------------------------------
; hosts_lookup(name, path) -> rax = address or -ENOENT
;   name is lower case without a final dot. Lines: ADDRESS NAME [ALIAS...],
;   '#' starts a comment; names compare without regard to case.
; -----------------------------------------------------------------------------
proc hosts_lookup, name, path
    uses rbx, r12, r13, r14, r15
    local data, abuf:24
    mov rdi, [path]
    call nk_read_file
    .if rax < 0
        return -ENOENT
    .endif
    mov [data], rax
    mov rbx, rax                        ; rbx = cursor in the file
    mov r15, -ENOENT                    ; result
    .while byte [rbx]
        ; ---- address: the first word of the line ----
        call .skip_blanks
        lea rdi, [abuf]
        xor ecx, ecx
        .while 1
            mov al, [rbx]
            .break al == 0 || al == 10
            .break al == '#'
            __is_blank
            .break zero
            .if ecx u< 23
                mov [rdi + rcx], al
                inc ecx
            .endif
            inc rbx
        .endw
        mov byte [rdi + rcx], 0
        ip_parse rdi
        .if rax >= 0
            mov r14, rax                ; the address of this line
            ; ---- names after it ----
            .while 1
                call .skip_blanks
                mov al, [rbx]
                .break al == 0 || al == 10 || al == '#'
                mov r12, rbx            ; word start
                .while 1
                    mov al, [rbx]
                    .break al == 0 || al == 10 || al == '#'
                    __is_blank
                    .break zero
                    inc rbx
                .endw
                ; compare [r12, rbx) with name, ignoring case
                mov rsi, [name]
                mov rdi, r12
                .while rdi u< rbx
                    mov al, [rdi]
                    __lower_al
                    .break al != byte [rsi]
                    inc rdi
                    inc rsi
                .endw
                .if rdi == rbx && byte [rsi] == 0
                    mov r15, r14
                    jmp .found
                .endif
            .endw
        .endif
        ; ---- to the next line ----
        .while 1
            mov al, [rbx]
            .break al == 0
            inc rbx
            .break al == 10
        .endw
    .endw
.found:
    mov rdi, [data]
    call nk_free_file
    return r15

.skip_blanks:                           ; rbx past spaces and tabs
    mov al, [rbx]
    __is_blank
    jne .sb_done
    inc rbx
    jmp .skip_blanks
.sb_done:
    ret
endproc

; -----------------------------------------------------------------------------
; read_conf(path, conf*) - fill conf: [+0] server address (dword),
;   [+4] port (dword), [+8] timeout ms (qword), [+16] attempts (qword).
;   Defaults: 127.0.0.1 port 53 (as the C library does when there is no
;   nameserver line), DEF_TIMEOUT, DEF_ATTEMPTS. Understood lines:
;     nameserver A.B.C.D[:PORT]     the first IPv4 one counts (":PORT" is a
;                                   nasmkit extension for tests)
;     options timeout:N attempts:N  N seconds / tries (1-30 / 1-5)
; -----------------------------------------------------------------------------
proc read_conf, path, conf
    uses rbx, r12, r13, r14, r15
    local data, abuf:24
    mov r15, [conf]
    mov dword [r15], INADDR_LOOPBACK
    mov dword [r15 + 4], DNS_PORT
    mov qword [r15 + 8], DEF_TIMEOUT
    mov qword [r15 + 16], DEF_ATTEMPTS
    xor r14d, r14d                      ; 1 once a nameserver was taken
    mov rdi, [path]
    call nk_read_file
    .if rax < 0
        return
    .endif
    mov [data], rax
    mov rbx, rax
    .while byte [rbx]
        call .skip_blanks
        ; ---- nameserver ----
        lea rsi, [kw_nameserver]
        mov ecx, kw_nameserver_len
        call .keyword
        .if rax != 0 && r14 == 0
            call .skip_blanks
            lea rdi, [abuf]
            xor ecx, ecx
            .while 1
                mov al, [rbx]
                .break al == 0 || al == 10 || al == ':' || al == '#'
                __is_blank
                .break zero
                .if ecx u< 23
                    mov [rdi + rcx], al
                    inc ecx
                .endif
                inc rbx
            .endw
            mov byte [rdi + rcx], 0
            ip_parse rdi
            .if rax >= 0
                mov [r15], eax
                mov r14d, 1
                .if byte [rbx] == ':'
                    inc rbx
                    call .number
                    .if rax u>= 1 && rax u<= 65535
                        mov [r15 + 4], eax
                    .endif
                .endif
            .endif
        .endif
        ; ---- options ----
        lea rsi, [kw_options]
        mov ecx, kw_options_len
        call .keyword
        .if rax
            .while 1
                call .skip_blanks
                mov al, [rbx]
                .break al == 0 || al == 10 || al == '#'
                lea rsi, [kw_timeout]
                mov ecx, kw_timeout_len
                call .prefix
                .if rax
                    call .number
                    .if rax u>= 1 && rax u<= 30
                        imul rax, rax, 1000
                        mov [r15 + 8], rax
                    .endif
                .endif
                lea rsi, [kw_attempts]
                mov ecx, kw_attempts_len
                call .prefix
                .if rax
                    call .number
                    .if rax u>= 1 && rax u<= 5
                        mov [r15 + 16], rax
                    .endif
                .endif
                .while 1                ; skip the rest of this option
                    mov al, [rbx]
                    .break al == 0 || al == 10
                    __is_blank
                    .break zero
                    inc rbx
                .endw
            .endw
        .endif
        .while 1                        ; to the next line
            mov al, [rbx]
            .break al == 0
            inc rbx
            .break al == 10
        .endw
    .endw
    mov rdi, [data]
    call nk_free_file
    return

.skip_blanks:
    mov al, [rbx]
    __is_blank
    jne .sb_done
    inc rbx
    jmp .skip_blanks
.sb_done:
    ret

; .prefix: rsi/ecx = text; if rbx starts with it, skip it, rax = 1
.prefix:
    xor eax, eax
    mov rdi, rbx
    repe cmpsb
    jne .p_no
    mov rbx, rdi
    inc eax
.p_no:
    ret

; .keyword: like .prefix, but a blank must follow the word
.keyword:
    xor eax, eax
    mov rdi, rbx
    repe cmpsb
    jne .k_no
    mov dl, [rdi]
    cmp dl, ' '
    je .k_yes
    cmp dl, 9
    jne .k_no
.k_yes:
    mov rbx, rdi
    inc eax
.k_no:
    ret

; .number: decimal at rbx -> rax (0 if none or too big), rbx past it
.number:
    xor eax, eax
.n_digit:
    movzx edx, byte [rbx]
    sub edx, '0'
    cmp edx, 9
    ja .n_done
    imul rax, rax, 10
    add rax, rdx
    inc rbx
    cmp rax, 1000000
    jb .n_digit
    xor eax, eax
.n_skip:                                ; absurdly long: ignore the value
    movzx edx, byte [rbx]
    sub edx, '0'
    cmp edx, 9
    ja .n_done
    inc rbx
    jmp .n_skip
.n_done:
    ret
endproc

; -----------------------------------------------------------------------------
; skip_name(msg, len, pos) -> rax = position after a (possibly compressed)
;   DNS name, or -1 if it runs past the end or is malformed
; -----------------------------------------------------------------------------
skip_name:
.label:
    cmp rdx, rsi
    jae .bad
    movzx eax, byte [rdi + rdx]
    test eax, eax
    jz .end
    mov ecx, eax
    and ecx, 0xC0
    cmp ecx, 0xC0
    je .pointer
    test ecx, ecx
    jnz .bad                            ; 0x40 / 0x80: not used in DNS
    lea rdx, [rdx + rax + 1]
    jmp .label
.end:
    lea rax, [rdx + 1]
    ret
.pointer:                               ; a pointer ends the name: 2 bytes
    lea rax, [rdx + 2]
    cmp rax, rsi
    ja .bad
    ret
.bad:
    mov rax, -1
    ret

; be16 at [rdi + rdx] -> eax
%macro __be16 1                         ; offset expression
    movzx eax, word [rdi + %1]
    xchg al, ah
%endmacro

; -----------------------------------------------------------------------------
; parse_reply(msg, len) -> rax = first A record's address, or -errno
;   The id and the QR bit were checked by the caller.
; -----------------------------------------------------------------------------
parse_reply:
    push rbx
    push r12
    push r13
    mov rbx, rdi                        ; message
    mov r12, rsi                        ; length
    movzx eax, byte [rbx + 3]
    and eax, 0x0F                       ; RCODE
    jz .rcode_ok
    cmp eax, 3                          ; NXDOMAIN: the name does not exist
    mov rax, -ENOENT
    je .ret
    mov rax, -EIO                       ; SERVFAIL, REFUSED ...
    jmp .ret
.rcode_ok:
    mov rdi, rbx
    __be16 4
    mov r13d, eax                       ; questions
    mov edx, 12
.question:
    test r13d, r13d
    jz .answers
    mov rdi, rbx
    mov rsi, r12
    call skip_name
    test rax, rax
    js .broken
    lea rdx, [rax + 4]                  ; type, class
    cmp rdx, r12
    ja .broken
    dec r13d
    jmp .question
.answers:
    mov rdi, rbx
    __be16 6
    mov r13d, eax                       ; answers
.answer:
    test r13d, r13d
    jz .no_address
    mov rdi, rbx
    mov rsi, r12
    call skip_name
    test rax, rax
    js .broken
    lea rdx, [rax + 10]                 ; type, class, ttl, rdlength
    cmp rdx, r12
    ja .broken
    mov rdi, rbx
    mov rcx, rax                        ; start of the fixed part
    __be16 rcx + 8
    mov r8d, eax                        ; rdlength
    lea r9, [rdx + r8]
    cmp r9, r12
    ja .broken
    __be16 rcx
    cmp eax, 1                          ; type A
    jne .next
    __be16 rcx + 2
    cmp eax, 1                          ; class IN
    jne .next
    cmp r8d, 4
    jne .next
    mov eax, [rbx + rdx]                ; the address, already network order
    jmp .ret
.next:                                  ; e.g. the CNAME before the A record
    mov rdx, r9
    dec r13d
    jmp .answer
.no_address:
    mov rax, -ENOENT
    jmp .ret
.broken:
    mov rax, -EIO
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; mono_ms() -> rax = milliseconds on the monotonic clock
; -----------------------------------------------------------------------------
mono_ms:
    sub rsp, 24
    mov edi, CLOCK_MONOTONIC
    mov rsi, rsp
    mov eax, SYS_clock_gettime
    syscall
    imul rcx, [rsp], 1000
    mov rax, [rsp + 8]
    xor edx, edx
    mov r8d, 1000000
    div r8
    add rax, rcx
    add rsp, 24
    ret

; -----------------------------------------------------------------------------
; dns_query(name, conf*) -> rax = address or -errno
;   One UDP socket connected to the server (so only its replies arrive),
;   the query sent up to conf.attempts times, each followed by a wait of
;   conf.timeout ms. Replies with another id are ignored.
; -----------------------------------------------------------------------------
proc dns_query, name, conf
    uses rbx, r12, r13, r14, r15
    local q:DNS_MAX, r:DNS_MAX, sa:16, pfd:8, qlen, id, deadline, err
    mov qword [err], -ETIMEDOUT
    ; ---- the query: header ----
    lea rdi, [id]
    mov qword [rdi], 0
    sys_getrandom rdi, 2, GRND_NONBLOCK
    .if rax != 2
        call mono_ms
        mov [id], rax
    .endif
    lea rbx, [q]
    mov ax, [id]
    mov [rbx], ax                       ; id (any byte order will do)
    mov dword [rbx + 2], 0x01000001     ; flags 0x0100 (RD), QDCOUNT 1
    mov dword [rbx + 6], 0              ; ANCOUNT, NSCOUNT
    mov word [rbx + 10], 0              ; ARCOUNT
    ; ---- QNAME: "www.example.com" -> 3www7example3com0 ----
    mov rsi, [name]
    lea rdi, [rbx + 12]
    .while 1
        mov r8, rdi                     ; the length byte of this label
        inc rdi
        xor ecx, ecx
        .while 1
            mov al, [rsi]
            .break al == 0 || al == '.'
            mov [rdi], al
            inc rdi
            inc rsi
            inc ecx
        .endw
        .if ecx == 0 || ecx u> 63
            return -EINVAL              ; empty label ("a..b") or too long
        .endif
        mov [r8], cl
        .break byte [rsi] == 0
        inc rsi
    .endw
    mov byte [rdi], 0
    mov dword [rdi + 1], 0x01000100     ; QTYPE A (1), QCLASS IN (1)
    add rdi, 5
    sub rdi, rbx
    mov [qlen], rdi
    ; ---- the socket ----
    sys_socket AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0
    .if rax < 0
        return rax
    .endif
    mov r12, rax                        ; r12 = socket
    mov r15, [conf]
    lea rdi, [sa]
    mov word [rdi], AF_INET
    mov eax, [r15 + 4]
    xchg al, ah
    mov [rdi + 2], ax
    mov eax, [r15]
    mov [rdi + 4], eax
    mov qword [rdi + 8], 0
    sys_connect r12, rdi, 16
    .if rax < 0
        mov [err], rax
        jmp .done
    .endif
    mov r13, [r15 + 16]                 ; attempts left
    .while r13 > 0
        dec r13
        lea rsi, [q]
        sys_sendto r12, rsi, qword [qlen], MSG_NOSIGNAL, 0, 0
        .if rax < 0
            mov [err], rax
            .continue
        .endif
        call mono_ms
        add rax, [r15 + 8]
        mov [deadline], rax
        .while 1                        ; wait for the right reply
            call mono_ms
            mov r14, [deadline]
            sub r14, rax                ; ms left
            .break r14 <= 0
            lea rdi, [pfd]
            mov dword [rdi], r12d
            mov dword [rdi + 4], POLLIN
            sys_poll rdi, 1, r14
            .continue rax == -EINTR
            .break rax <= 0            ; timeout or error: try again
            lea rsi, [r]
            sys_recvfrom r12, rsi, DNS_MAX, 0, 0, 0
            .if rax < 0
                .continue rax == -EINTR
                mov [err], rax          ; e.g. -ECONNREFUSED: nobody there
                .break
            .endif
            .continue rax < 12         ; too short for a header
            lea rdi, [r]
            mov cx, [id]
            .continue cx != word [rdi]  ; not our query: keep waiting
            .continue byte [rdi + 2] >= 0 ; QR bit clear: not a response
            mov rsi, rax
            call parse_reply
            mov [err], rax
            jmp .done
        .endw
    .endw
.done:
    sys_close r12
    return qword [err]
endproc

; -----------------------------------------------------------------------------
; nk_resolve(name) -> rax = IPv4 address or -errno
; -----------------------------------------------------------------------------
proc nk_resolve, name
    uses rbx
    local lname:264, conf:24
    ; a numeric address needs no lookup
    ip_parse qword [name]
    .if rax >= 0
        return rax
    .endif
    ; lower-case copy without the final dot
    mov rsi, [name]
    lea rdi, [lname]
    xor ecx, ecx
    .while 1
        mov al, [rsi + rcx]
        .break al == 0
        .if ecx u>= 255
            return -EINVAL
        .endif
        __lower_al
        mov [rdi + rcx], al
        inc ecx
    .endw
    .if ecx != 0 && byte [rdi + rcx - 1] == '.'
        dec ecx
    .endif
    .if ecx == 0 || ecx u> NAME_MAX_LEN
        return -EINVAL
    .endif
    mov byte [rdi + rcx], 0
    ; /etc/hosts
    lea rdi, [env_hosts]
    call nk_getenv
    .if rax == 0
        lea rax, [hosts_path]
    .endif
    lea rdi, [lname]
    invoke hosts_lookup, rdi, rax
    .if rax >= 0
        return rax
    .endif
    ; DNS
    lea rdi, [env_resolv]
    call nk_getenv
    .if rax == 0
        lea rax, [resolv_path]
    .endif
    lea rsi, [conf]
    invoke read_conf, rax, rsi
    lea rdi, [lname]
    lea rsi, [conf]
    invoke dns_query, rdi, rsi
endproc

; =============================================================================
;  TCP
; =============================================================================

; -----------------------------------------------------------------------------
; nk_tcp_connect(host, port, timeout_ms) -> rax = socket or -errno
;   A non-blocking connect, a poll for at most timeout_ms, then the socket
;   is switched back to blocking mode.
; -----------------------------------------------------------------------------
proc nk_tcp_connect, host, port, timeout
    uses rbx, r12
    local sa:16, pfd:8, soerr, slen
    resolve qword [host]
    .if rax < 0
        return rax
    .endif
    mov rbx, rax                        ; the address
    sys_socket AF_INET, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0
    .if rax < 0
        return rax
    .endif
    mov r12, rax                        ; r12 = socket
    lea rdi, [sa]
    mov word [rdi], AF_INET
    mov rax, [port]
    xchg al, ah
    mov [rdi + 2], ax
    mov [rdi + 4], ebx
    mov qword [rdi + 8], 0
    sys_connect r12, rdi, 16
    .if rax == -EINPROGRESS
        .repeat
            lea rdi, [pfd]
            mov dword [rdi], r12d
            mov dword [rdi + 4], POLLOUT
            sys_poll rdi, 1, qword [timeout]
        .until rax != -EINTR
        .if rax == 0
            mov rax, -ETIMEDOUT
            jmp .fail
        .endif
        .if rax < 0
            jmp .fail
        .endif
        ; connected or failed: SO_ERROR tells which
        mov qword [soerr], 0
        mov qword [slen], 4
        lea rdi, [soerr]
        lea rsi, [slen]
        sys_getsockopt r12, SOL_SOCKET, SO_ERROR, rdi, rsi
        .if rax < 0
            jmp .fail
        .endif
        mov eax, [soerr]
        .if eax
            neg rax
            jmp .fail
        .endif
    .elseif rax < 0
        jmp .fail
    .endif
    ; back to blocking mode
    sys_fcntl r12, F_GETFL, 0
    and rax, ~O_NONBLOCK
    sys_fcntl r12, F_SETFL, rax
    return r12
.fail:
    mov rbx, rax
    sys_close r12
    return rbx
endproc

; -----------------------------------------------------------------------------
; nk_tcp_listen(port, addr) -> rax = listening socket or -errno
; -----------------------------------------------------------------------------
proc nk_tcp_listen, port, addr
    uses rbx, r12
    local sa:16, one
    sys_socket AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0
    .if rax < 0
        return rax
    .endif
    mov r12, rax
    mov qword [one], 1
    lea rdi, [one]
    sys_setsockopt r12, SOL_SOCKET, SO_REUSEADDR, rdi, 4
    lea rdi, [sa]
    mov word [rdi], AF_INET
    mov rax, [port]
    xchg al, ah
    mov [rdi + 2], ax
    mov eax, [addr]
    mov [rdi + 4], eax
    mov qword [rdi + 8], 0
    sys_bind r12, rdi, 16
    .if rax < 0
        jmp .fail
    .endif
    sys_listen r12, 128
    .if rax < 0
        jmp .fail
    .endif
    return r12
.fail:
    mov rbx, rax
    sys_close r12
    return rbx
endproc

; -----------------------------------------------------------------------------
; nk_tcp_accept(fd) -> rax = client socket or -errno, rdx = client address,
;   rcx = client port. Interrupted calls and connections that were reset
;   before they were accepted are retried.
; -----------------------------------------------------------------------------
proc nk_tcp_accept, fd
    local sa:16, slen
    .repeat
        mov qword [slen], 16
        lea rsi, [sa]
        lea rdx, [slen]
        sys SYS_accept4, qword [fd], rsi, rdx, SOCK_CLOEXEC
    .until rax != -EINTR && rax != -ECONNABORTED
    .if rax >= 0
        mov edx, [sa + 4]
        movzx ecx, word [sa + 2]
        xchg cl, ch
    .endif
endproc

; -----------------------------------------------------------------------------
; nk_sock_port(fd) -> rax = local port of the socket, or -errno
; -----------------------------------------------------------------------------
proc nk_sock_port, fd
    local sa:16, slen
    mov qword [slen], 16
    lea rsi, [sa]
    lea rdx, [slen]
    sys SYS_getsockname, qword [fd], rsi, rdx
    .if rax >= 0
        movzx eax, word [sa + 2]
        xchg al, ah
    .endif
endproc

; -----------------------------------------------------------------------------
; nk_sock_send_all(fd, buf, len) -> rax = len or -errno
; -----------------------------------------------------------------------------
nk_sock_send_all:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                        ; fd
    mov r12, rsi                        ; next byte
    mov r13, rdx                        ; bytes left
    mov r14, rdx                        ; the total, returned
.send:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov r10d, MSG_NOSIGNAL
    xor r8d, r8d
    xor r9d, r9d
    mov eax, SYS_sendto
    syscall
    cmp rax, -EINTR
    je .send
    test rax, rax
    js .ret
    add r12, rax
    sub r13, rax
    jmp .send
.done:
    mov rax, r14
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_sock_recv(fd, buf, size, timeout_ms) -> rax = bytes (0: peer closed),
;   -ETIMEDOUT or -errno. timeout_ms < 0: no time limit.
; -----------------------------------------------------------------------------
proc nk_sock_recv, fd, buf, size, timeout
    local pfd:8
    .if qword [timeout] >= 0
        .repeat
            lea rdi, [pfd]
            mov eax, [fd]
            mov [rdi], eax
            mov dword [rdi + 4], POLLIN
            sys_poll rdi, 1, qword [timeout]
        .until rax != -EINTR
        .if rax == 0
            return -ETIMEDOUT
        .endif
        .if rax < 0
            return rax
        .endif
    .endif
    .repeat
        sys_recvfrom qword [fd], qword [buf], qword [size], 0, 0, 0
    .until rax != -EINTR
endproc

; -----------------------------------------------------------------------------
; nk_sock_timeout(fd, ms) -> rax = 0 or -errno
;   Sets SO_RCVTIMEO and SO_SNDTIMEO: blocking reads and writes give up
;   with -EAGAIN after ms milliseconds (0 = wait forever).
; -----------------------------------------------------------------------------
proc nk_sock_timeout, fd, ms
    uses rbx
    local tv:16
    mov rax, [ms]
    xor edx, edx
    mov ecx, 1000
    div rcx
    mov [tv], rax                       ; seconds
    imul rdx, rdx, 1000
    mov [tv + 8], rdx                   ; microseconds
    lea rbx, [tv]
    sys_setsockopt qword [fd], SOL_SOCKET, SO_RCVTIMEO, rbx, 16
    .if rax < 0
        return rax
    .endif
    sys_setsockopt qword [fd], SOL_SOCKET, SO_SNDTIMEO, rbx, 16
endproc
