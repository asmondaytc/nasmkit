; serve.asm - httpd: everything about one connection
;
;   serve_client(fd, peer)   read requests and answer them until the
;                            client is done (runs in the forked child)
;
; A request goes through three steps:
;   read_request   the request line and the headers (keep-alive, body?)
;   decode_target  "/a%20b/c.txt?x=1" -> "/a b/c.txt", refusing ".."
;   respond        open the path beneath the served directory, then a
;                  file, an index.html, a directory listing or an error
%include "httpd.inc"

%define DENTS_STEP  65536               ; directory entries read per call
%define DT_DIR      4
%define REL_SZ      (PATH_MAX_LEN + 32)
%define DT_REG      8

; mime EXT, TYPE - one entry of the Content-Type table
%macro mime 2
  [section .rodata]
  %%e: db %1, 0
  %%t: db %2, 0
  [section .data]
  dq %%e, %%t
%endmacro

section .data
mime_table:
    mime "html", "text/html; charset=utf-8"
    mime "htm",  "text/html; charset=utf-8"
    mime "txt",  "text/plain; charset=utf-8"
    mime "md",   "text/plain; charset=utf-8"
    mime "asm",  "text/plain; charset=utf-8"
    mime "inc",  "text/plain; charset=utf-8"
    mime "c",    "text/plain; charset=utf-8"
    mime "h",    "text/plain; charset=utf-8"
    mime "css",  "text/css; charset=utf-8"
    mime "js",   "text/javascript; charset=utf-8"
    mime "json", "application/json"
    mime "xml",  "application/xml"
    mime "svg",  "image/svg+xml"
    mime "png",  "image/png"
    mime "jpg",  "image/jpeg"
    mime "jpeg", "image/jpeg"
    mime "gif",  "image/gif"
    mime "webp", "image/webp"
    mime "ico",  "image/x-icon"
    mime "bmp",  "image/bmp"
    mime "pdf",  "application/pdf"
    mime "wasm", "application/wasm"
    mime "zip",  "application/zip"
    mime "gz",   "application/gzip"
    mime "mp3",  "audio/mpeg"
    mime "wav",  "audio/wav"
    mime "mp4",  "video/mp4"
    dq 0

section .rodata
type_default:   db "application/octet-stream", 0
type_html:      db "text/html; charset=utf-8", 0
slash:          db "/", 0

section .bss
cfd:        resq 1                      ; the client socket
keepalive:  resq 1                      ; 1: another request may follow
is_head:    resq 1                      ; 1: HEAD, no body in the answer
bad_method: resq 1                      ; 1: neither GET nor HEAD
minor:      resq 1                      ; HTTP/1.x
tpath:      resq 1                      ; the path part of the target (raw)
tpath_len:  resq 1
peer_s:     resb 16                     ; "a.b.c.d" for the log
rd:         resb NkReader_size
reqline:    resb LINE_MAX_LEN + 8       ; the request line (for the log)
target:     resb LINE_MAX_LEN + 8
path:       resb PATH_MAX_LEN + 16      ; decoded, starts with '/'
rpath:        resb REL_SZ      ; relative to the served directory
drain:      resb 4096                   ; what a client sends after the end
statbuf:    resb STAT_SIZE
how:        resq 3                      ; struct open_how for openat2
extbuf:     resb 8
; growing buffers (buf.inc, vec.inc), one set per connection: this runs in
; the forked child, so each child has its own (all zeros = empty)
out:        resb NkBuf_size             ; the answer: headers and small bodies
body:       resb NkBuf_size             ; an error page, a redirect, a listing
xhdr:       resb NkBuf_size             ; extra header lines (Location)
logb:       resb NkBuf_size             ; one log line
dents:      resb NkBuf_size             ; a directory's raw entries
names:      resb Vec_size               ; pointers to the names in dents

section .text


; =============================================================================
proc serve_client, fd, peer
    uses rbx
    mov rbx, [fd]
    mov [cfd], rbx
    ip_format qword [peer], peer_s
    imul rax, [timeout_s], 1000
    sock_timeout rbx, rax               ; stalled reads and writes give up
    reader_init rd, rbx
    .while 1
        ; the whole request head must arrive within the time limit, or
        ; SIGALRM ends this child (one read can be slow, many slow reads
        ; one after another are caught too)
        sys SYS_alarm, qword [timeout_s]
        call read_request
        .break rax < 0                  ; closed, timed out, broken
        .if rax != 0
            mov qword [keepalive], 0
            invoke send_error, rax
            .break
        .endif
        sys SYS_alarm, 0                ; sending is limited by SO_SNDTIMEO
        call respond
        .break rax < 0
        .break qword [keepalive] == 0
    .endw
    ; close politely: say we are done, then read what the client still
    ; sends, so the kernel does not answer it with a reset that could
    ; destroy the response before the client has read it
    sys SYS_alarm, 2                    ; (a client that keeps sending
    sys SYS_shutdown, rbx, SHUT_WR      ; cannot keep us here for ever)
    .repeat
        sock_recv rbx, drain, 4096, 1000
    .until rax <= 0
    sys_close rbx
    buf_free out                        ; (the child exits next; tidy anyway)
    buf_free body
    buf_free xhdr
    buf_free logb
    buf_free dents
    vec_free names
endproc

; =============================================================================
;  Reading a request
; =============================================================================

; get_line() -> rax = line (NUL-terminated, CR removed), rdx = length;
;   rax = -1 at the end of input or on error, rax = -2 for a line that is
;   too long (or cut off by the end of input)
get_line:
    read_line rd
    .if rax <= 0
        mov rax, -1
        ret
    .endif
    .if rcx == 0
        mov rax, -2
        ret
    .endif
    .if rdx != 0 && byte [rax + rdx - 1] == 13
        dec rdx
    .endif
    mov byte [rax + rdx], 0             ; over the CR or the newline
    ret

; read_request() -> rax = 0: a request to answer; rax > 0: an HTTP status
;   to answer with (400, 414, 505); rax < 0: give up silently
proc read_request
    uses rbx, r12, r13, r14, r15
    mov qword [is_head], 0
    mov qword [bad_method], 0
    mov word [reqline], '-'             ; the log shows "-" until a line came
    ; ---- the request line (empty lines before it are allowed) ----
    .repeat
        call get_line
        .if rax == -2
            return 400
        .endif
        .if rax < 0
            return -1
        .endif
    .until rdx != 0
    .if rdx u> LINE_MAX_LEN
        return 414
    .endif
    ; keep a copy (the reader's buffer is reused), control characters
    ; made harmless for the log
    xor ecx, ecx
    .while rcx u< rdx
        mov r8b, [rax + rcx]
        .if r8b u< 32 || r8b == 127
            mov r8b, '?'
        .endif
        mov [reqline + rcx], r8b
        inc rcx
    .endw
    mov byte [reqline + rcx], 0
    ; ---- METHOD SP TARGET SP VERSION ----
    lea rbx, [reqline]
    str_chr rbx, ' '
    .if rax == 0
        return 400
    .endif
    mov r12, rax                        ; first space
    lea r13, [rax + 1]                  ; target
    str_chr r13, ' '
    .if rax == 0
        return 400
    .endif
    mov r14, rax                        ; second space
    lea r15, [rax + 1]                  ; version
    mov rcx, r14
    sub rcx, r13                        ; target length
    .if rcx == 0
        return 400
    .endif
    mov rdi, target
    mov rsi, r13
    rep movsb
    mov byte [rdi], 0
    str_eq r15, "HTTP/1.1"
    .if rax
        mov qword [minor], 1
    .else
        str_eq r15, "HTTP/1.0"
        .if rax == 0
            str_starts r15, "HTTP/"
            .if rax
                return 505
            .endif
            return 400
        .endif
        mov qword [minor], 0
    .endif
    ; the method (compared in a copy cut at the first space)
    mov byte [r12], 0
    str_eq rbx, "GET"
    .if rax == 0
        str_eq rbx, "HEAD"
        .if rax
            mov qword [is_head], 1
        .else
            mov qword [bad_method], 1
        .endif
    .endif
    mov byte [r12], ' '
    ; ---- headers, up to an empty line ----
    xor r12d, r12d                      ; "Connection: close" seen
    xor r13d, r13d                      ; "Connection: keep-alive" seen
    xor r14d, r14d                      ; a body follows
    xor r15d, r15d                      ; header count
    .while 1
        call get_line
        .if rax == -2
            return 400
        .endif
        .if rax < 0
            return -1
        .endif
        .break rdx == 0
        inc r15
        .if r15 u> 100
            return 400
        .endif
        mov rbx, rax
        str_lower rbx                   ; names and the values we look at
        str_starts rbx, "connection:"   ; are case-insensitive
        .if rax
            str_find rbx, "close"
            .if rax
                mov r12d, 1
            .endif
            str_find rbx, "keep-alive"
            .if rax
                mov r13d, 1
            .endif
            .continue
        .endif
        str_starts rbx, "transfer-encoding:"
        .if rax
            mov r14d, 1
            .continue
        .endif
        str_starts rbx, "content-length:"
        .if rax
            lea rdi, [rbx + 15]
            .while byte [rdi] == ' ' || byte [rdi] == 9
                inc rdi
            .endw
            .if byte [rdi] != '0' || byte [rdi + 1] != 0
                mov r14d, 1
            .endif
        .endif
    .endw
    ; ---- keep the connection open afterwards? ----
    xor eax, eax
    .if qword [minor] == 1
        .if r12 == 0
            mov eax, 1                  ; 1.1: yes unless "close"
        .endif
    .else
        mov rax, r13                    ; 1.0: only if asked
    .endif
    .if r14 != 0
        xor eax, eax                    ; a body we do not read: close after
    .endif
    mov [keepalive], rax
    return 0
endproc

; hexval(al) -> eax = 0-15, or -1 if al is not a hex digit
hexval:
    movzx eax, al
    .if eax u>= '0' && eax u<= '9'
        sub eax, '0'
        ret
    .endif
    or eax, 0x20                        ; lower case
    .if eax u>= 'a' && eax u<= 'f'
        sub eax, 'a' - 10
        ret
    .endif
    mov eax, -1
    ret

; decode_target() -> rax = 0 and path filled, or an HTTP status
;   "/a%20b/c.txt?q" -> path "/a b/c.txt". Refused: no leading '/', a bad
;   %-escape, %00, a ".." segment (also when written %2e%2e), too long.
proc decode_target
    uses rbx, r12
    ; absolute form "http://host/path" (proxies send it; HTTP/1.1 allows it)
    str_starts target, "http://"
    lea rsi, [target]
    .if rax
        lea rbx, [target + 7]
        str_chr rbx, '/'
        .if rax == 0
            lea rax, [slash]
        .endif
        mov rsi, rax
    .endif
    .if byte [rsi] != '/'
        return 400
    .endif
    mov [tpath], rsi
    lea rdi, [path]
    xor ecx, ecx                        ; decoded length
    .while 1
        mov al, [rsi]
        .break al == 0 || al == '?' || al == '#'
        .if al == '%'
            mov al, [rsi + 1]
            call hexval
            .if eax == -1
                return 400
            .endif
            mov r8d, eax
            mov al, [rsi + 2]
            call hexval
            .if eax == -1
                return 400
            .endif
            shl r8d, 4
            or eax, r8d
            .if eax == 0
                return 400              ; %00 would cut the path short
            .endif
            add rsi, 2
        .endif
        .if ecx u>= PATH_MAX_LEN
            return 414
        .endif
        mov [rdi + rcx], al
        inc ecx
        inc rsi
    .endw
    mov byte [rdi + rcx], 0
    mov rax, rsi
    sub rax, [tpath]
    mov [tpath_len], rax
    ; ---- no ".." segment anywhere ----
    lea rbx, [path]
    .while byte [rbx]
        .if byte [rbx] == '/'
            inc rbx
            .continue
        .endif
        mov r12, rbx                    ; a segment starts
        .while byte [rbx] != 0 && byte [rbx] != '/'
            inc rbx
        .endw
        mov rax, rbx
        sub rax, r12
        .if rax == 2 && word [r12] == '..'
            return 403
        .endif
    .endw
    return 0
endproc

; =============================================================================
;  Answering
; =============================================================================

; reason(status) -> rax = the reason phrase
proc reason, status
    mov rax, [status]
    .if rax == 200
        lea rax, [.ok]
    .elseif rax == 301
        lea rax, [.moved]
    .elseif rax == 400
        lea rax, [.bad]
    .elseif rax == 403
        lea rax, [.forbidden]
    .elseif rax == 404
        lea rax, [.notfound]
    .elseif rax == 414
        lea rax, [.toolong]
    .elseif rax == 501
        lea rax, [.notimpl]
    .elseif rax == 505
        lea rax, [.version]
    .else
        lea rax, [.error]
    .endif
    return rax
[section .rodata]
.ok:        db "OK", 0
.moved:     db "Moved Permanently", 0
.bad:       db "Bad Request", 0
.forbidden: db "Forbidden", 0
.notfound:  db "Not Found", 0
.toolong:   db "URI Too Long", 0
.notimpl:   db "Not Implemented", 0
.version:   db "HTTP Version Not Supported", 0
.error:     db "Internal Server Error", 0
__SECT__
endproc

; log_request(status, bytes) - one line to the log (stdout or the -l file),
;   written with a single write so the lines of several children never mix
proc log_request, status, bytes
    .if qword [log_fd] == -1
        return
    .endif
    buf_clear logb
    buf_print logb, `%s "%s" %d %d\n`, peer_s, reqline, qword [status], qword [bytes]
    buf_write logb, qword [log_fd]
endproc

; put_head(status, type, length, extra) - the status line and the headers
;   into out (emptied first); extra is more header lines or ""
proc put_head, status, type, length, extra
    uses rbx
    buf_clear out
    invoke reason, qword [status]
    mov rbx, rax
    lea rcx, [.close]
    .if qword [keepalive] != 0
        lea rcx, [.keep]
    .endif
    buf_print out, `HTTP/1.1 %d %s\r\nServer: nasmkit-httpd\r\nContent-Type: %s\r\nContent-Length: %d\r\nConnection: %s\r\n%s\r\n`, qword [status], rbx, qword [type], qword [length], rcx, qword [extra]
[section .rodata]
.close: db "close", 0
.keep:  db "keep-alive", 0
__SECT__
endproc

; send_out() -> rax = 0 or -errno: everything in out, in one send
proc send_out
    sock_send_all qword [cfd], qword [out + NkBuf.data], qword [out + NkBuf.len]
endproc

; send_body(status, type, extra) -> rax = 0 or -errno: the headers and the
;   text in body (not for HEAD), sent together, then the log line
proc send_body, status, type, extra
    invoke put_head, qword [status], qword [type], qword [body + NkBuf.len], qword [extra]
    .if qword [is_head] == 0
        buf_add out, qword [body + NkBuf.data], qword [body + NkBuf.len]
    .endif
    call send_out
    .if rax < 0
        return rax
    .endif
    invoke log_request, qword [status], qword [body + NkBuf.len]
    return 0
endproc

; send_error(status) -> rax = 0 or -errno: a small HTML page
proc send_error, status
    uses rbx
    invoke reason, qword [status]
    mov rbx, rax
    buf_clear body
    buf_print body, `<!DOCTYPE html>\n<html><head><title>%d %s</title></head>\n<body><h1>%d %s</h1></body></html>\n`, qword [status], rbx, qword [status], rbx
    lea rcx, [.none]
    .if qword [status] == 501
        lea rcx, [.allow]
    .endif
    invoke send_body, qword [status], type_html, rcx
[section .rodata]
.none:  db 0
.allow: db `Allow: GET, HEAD\r\n`, 0
__SECT__
endproc

; content_type(name) -> rax = the Content-Type for the file name's extension
proc content_type, name
    uses rbx
    mov rbx, [name]
    str_chr rbx, '.'                    ; any dot at all?
    .if rax == 0
        return type_default
    .endif
    ; the last dot of the name
    xor edx, edx
    mov rsi, rbx
    .while byte [rsi]
        .if byte [rsi] == '.'
            mov rdx, rsi
        .elseif byte [rsi] == '/'
            xor edx, edx
        .endif
        inc rsi
    .endw
    .if rdx == 0
        return type_default
    .endif
    inc rdx
    ; a lower-case copy, at most 7 characters
    xor ecx, ecx
    .while byte [rdx + rcx] != 0
        .if ecx == 7
            return type_default
        .endif
        mov al, [rdx + rcx]
        mov [extbuf + rcx], al
        inc ecx
    .endw
    mov byte [extbuf + rcx], 0
    str_lower extbuf
    lea rbx, [mime_table]
    .while qword [rbx] != 0
        str_eq qword [rbx], extbuf
        .if rax
            return qword [rbx + 8]
        .endif
        add rbx, 16
    .endw
    return type_default
endproc

; open_beneath(relpath) -> rax = fd or -errno
;   openat2 with RESOLVE_BENEATH: the kernel itself refuses any path that
;   would leave the served directory, through ".." or a symbolic link
;   (-EXDEV). Kernels before 5.6 lack openat2: plain openat, where the
;   ".." check of decode_target is the only guard. O_NONBLOCK keeps a
;   FIFO from blocking the open (it is refused later as not a file).
proc open_beneath, relpath
    mov qword [how], O_RDONLY | O_NONBLOCK | O_CLOEXEC
    mov qword [how + 8], 0
    mov qword [how + 16], RESOLVE_BENEATH | RESOLVE_NO_MAGICLINKS
    sys SYS_openat2, qword [root_fd], qword [relpath], how, 24
    .if rax == -ENOSYS
        sys_openat qword [root_fd], qword [relpath], O_RDONLY | O_NONBLOCK | O_CLOEXEC
    .endif
endproc

; status_for(errno) -> rax = the HTTP status for a failed open
proc status_for, err
    mov rax, [err]
    .if rax == -ENOENT || rax == -ENOTDIR || rax == -ENAMETOOLONG
        return 404
    .endif
    .if rax == -EACCES || rax == -EPERM || rax == -EXDEV || rax == -ELOOP
        return 403
    .endif
    return 500
endproc

; respond() -> rax = 0, or < 0 when the connection is broken
proc respond
    uses rbx, r12, r13
    .if qword [bad_method] != 0
        invoke send_error, 501
        return rax
    .endif
    call decode_target
    .if rax != 0
        invoke send_error, rax
        return rax
    .endif
    ; the path relative to the served directory: no leading slashes,
    ; "." for the top
    lea rsi, [path]
    .while byte [rsi] == '/'
        inc rsi
    .endw
    .if byte [rsi] == 0
        lea rsi, [.dot]
    .endif
    str_copy rpath, rsi, REL_SZ
    invoke open_beneath, rpath
    .if rax < 0
        invoke status_for, rax
        invoke send_error, rax
        return rax
    .endif
    mov rbx, rax                        ; rbx = the open file or directory
    sys_fstat rbx, statbuf
    mov eax, [statbuf + st_mode]
    and eax, S_IFMT
    .if eax == S_IFREG
        invoke send_file, rbx, rpath
        mov r12, rax
        sys_close rbx
        return r12
    .endif
    .if eax != S_IFDIR
        sys_close rbx
        invoke send_error, 403          ; a device, a FIFO, a socket
        return rax
    .endif
    ; ---- a directory: "/dir" -> redirect to "/dir/" ----
    mov rcx, [tpath]
    add rcx, [tpath_len]
    .if byte [rcx - 1] != '/'
        sys_close rbx
        call redirect_slash
        return rax
    .endif
    ; ---- its index.html, or a listing ----
    .if word [rpath] == '.'               ; "." and its NUL
        str_copy rpath, "index.html", REL_SZ
    .else
        str_cat rpath, "/index.html", REL_SZ
    .endif
    invoke open_beneath, rpath
    .if rax >= 0
        mov r12, rax
        sys_fstat r12, statbuf
        mov eax, [statbuf + st_mode]
        and eax, S_IFMT
        .if eax == S_IFREG
            sys_close rbx
            invoke send_file, r12, rpath
            mov r13, rax
            sys_close r12
            return r13
        .endif
        sys_close r12
    .endif
    .if qword [listing_on] == 0         ; --no-listing / listing = no
        sys_close rbx
        invoke send_error, 403
        return rax
    .endif
    invoke send_listing, rbx
    mov r12, rax
    sys_close rbx
    return r12
[section .rodata]
.dot: db ".", 0
__SECT__
endproc

; redirect_slash() -> rax: 301 to the same path with a '/' added
proc redirect_slash
    buf_clear xhdr
    buf_print xhdr, `Location: %S/\r\n`, qword [tpath], qword [tpath_len]
    buf_clear body
    buf_print body, `<!DOCTYPE html>\n<html><body><a href="%S/">moved here</a></body></html>\n`, qword [tpath], qword [tpath_len]
    buf_cstr xhdr
    invoke send_body, 301, type_html, rax
endproc

; send_file(fd, name) -> rax = 0 or -errno: headers, then the bytes with
;   sendfile (the kernel copies from the file to the socket directly)
proc send_file, fd, name
    uses rbx, r12
    invoke content_type, qword [name]
    mov rbx, [statbuf + st_size]
    invoke put_head, 200, rax, rbx, .none
    call send_out
    .if rax < 0
        return rax
    .endif
    .if qword [is_head] == 0
        mov r12, rbx                    ; bytes left
        .while r12 > 0
            mov rdx, r12
            .if rdx > 0x40000000
                mov rdx, 0x40000000     ; at most 1 GiB per call
            .endif
            sys SYS_sendfile, qword [cfd], qword [fd], 0, rdx
            .continue rax == -EINTR
            .if rax <= 0
                .if rax == 0
                    mov rax, -EIO       ; the file got shorter meanwhile
                .endif
                return rax
            .endif
            sub r12, rax
        .endw
    .endif
    invoke log_request, 200, rbx
    return 0
[section .rodata]
.none: db 0
__SECT__
endproc

; =============================================================================
;  Directory listings
; =============================================================================

; put_html(cstr) - into body, with & < > " ' written as entities
proc put_html, s
    uses rbx
    mov rbx, [s]
    .while byte [rbx]
        movzx eax, byte [rbx]
        .if eax == '&'
            buf_add body, .amp, 5
        .elseif eax == '<'
            buf_add body, .lt, 4
        .elseif eax == '>'
            buf_add body, .gt, 4
        .elseif eax == '"'
            buf_add body, .quot, 6
        .elseif eax == "'"
            buf_add body, .apos, 5
        .else
            buf_byte body, rax
        .endif
        inc rbx
    .endw
[section .rodata]
.amp:  db "&amp;"
.lt:   db "&lt;"
.gt:   db "&gt;"
.quot: db "&quot;"
.apos: db "&#39;"
__SECT__
endproc

; put_url(cstr) - into body, percent-encoded: only A-Z a-z 0-9 - . _ ~
;   stay as they are
proc put_url, s
    uses rbx, r12
    mov rbx, [s]
    .while byte [rbx]
        movzx r12d, byte [rbx]
        mov ecx, r12d
        or ecx, 0x20
        .if ecx u>= 'a' && ecx u<= 'z'
            buf_byte body, r12
        .elseif r12d == '-' || r12d == '.' || r12d == '_' || r12d == '~'
            buf_byte body, r12
        .elseif r12d u>= '0' && r12d u<= '9'
            buf_byte body, r12
        .else
            buf_byte body, '%'
            lea rcx, [.hex]
            mov eax, r12d
            shr eax, 4
            movzx eax, byte [rcx + rax]
            buf_byte body, rax
            lea rcx, [.hex]
            and r12d, 15
            movzx eax, byte [rcx + r12]
            buf_byte body, rax
        .endif
        inc rbx
    .endw
[section .rodata]
.hex: db "0123456789ABCDEF"
__SECT__
endproc

; name_cmp(a, b) -> rax < 0, 0, > 0: two names, by their addresses in names
proc name_cmp, a, b
    mov rax, [a]
    mov rdx, [b]
    str_cmp qword [rax], qword [rdx]
endproc

; send_listing(dirfd) -> rax = 0 or -errno: an HTML list of the entries,
;   sorted by name, directories with a '/' after the name. No limit on the
;   number of entries or the size of the page: both are growing buffers.
proc send_listing, dfd
    uses rbx, r12, r13, r14
    ; ---- read every entry ----
    buf_clear dents
    .while 1
        buf_reserve dents, DENTS_STEP   ; rax = room for one call's worth
        sys_getdents64 qword [dfd], rax, DENTS_STEP
        .break rax <= 0
        buf_commit dents, rax
    .endw
    ; ---- collect the names (struct linux_dirent64: d_reclen at +16,
    ;      d_type at +18, d_name at +19); dents does not move any more ----
    .if qword [names + Vec.esize] == 0
        vec_init names, 8
    .else
        vec_clear names                 ; (a second listing on this connection)
    .endif
    mov r12, [dents + NkBuf.data]
    mov r13, r12
    add r13, [dents + NkBuf.len]        ; the end
    .while r12 u< r13
        lea r14, [r12 + 19]             ; the name
        movzx eax, word [r12 + 16]
        add r12, rax
        .continue word [r14] == '.'     ; "." (and its NUL)
        .if word [r14] == '..' && byte [r14 + 2] == 0
            .continue
        .endif
        ; directory or not? stat follows symbolic links, like a browser would
        sys_fstatat qword [dfd], r14, statbuf, 0
        mov byte [r14 - 1], DT_REG
        .if rax == 0
            mov eax, [statbuf + st_mode]
            and eax, S_IFMT
            .if eax == S_IFDIR
                mov byte [r14 - 1], DT_DIR
            .endif
        .endif
        vec_push names, r14
    .endw
    ; ---- sorted by name (byte order; names are all different) ----
    vec_sort_unstable names, name_cmp
    ; ---- the page ----
    buf_clear body
    buf_str body, .head1
    invoke put_html, path
    buf_str body, .head2
    invoke put_html, path
    buf_str body, .head3
    .if word [path] != '/'              ; not the top: a link up
        buf_str body, .up
    .endif
    xor r12d, r12d
    .while r12 u< qword [names + Vec.len]
        mov rax, [names + Vec.data]
        mov rbx, [rax + r12 * 8]
        buf_str body, .li1
        invoke put_url, rbx
        .if byte [rbx - 1] == DT_DIR
            buf_byte body, '/'
        .endif
        buf_str body, .li2
        invoke put_html, rbx
        .if byte [rbx - 1] == DT_DIR
            buf_byte body, '/'
        .endif
        buf_str body, .li3
        inc r12
    .endw
    buf_str body, .tail
    invoke send_body, 200, type_html, .none
[section .rodata]
.head1: db `<!DOCTYPE html>\n<html><head><meta charset="utf-8"><title>Index of `, 0
.head2: db `</title></head>\n<body><h1>Index of `, 0
.head3: db `</h1>\n<ul>\n`, 0
.up:    db `<li><a href="../">../</a></li>\n`, 0
.li1:   db `<li><a href="`, 0
.li2:   db `">`, 0
.li3:   db `</a></li>\n`, 0
.tail:  db `</ul>\n</body></html>\n`, 0
.none:  db 0
__SECT__
endproc
