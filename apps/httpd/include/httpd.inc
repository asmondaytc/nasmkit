; httpd.inc - shared declarations of httpd (a static-file web server)
%include "net.inc"
%include "file.inc"
%include "fmt.inc"
%include "str.inc"
%include "time.inc"
%include "buf.inc"
%include "vec.inc"

%define SYS_alarm          37
%define RESOLVE_NO_MAGICLINKS 0x02      ; openat2 how.resolve bits
%define RESOLVE_BENEATH       0x08
%define S_IFMT          0o170000
%define S_IFDIR         0o040000
%define S_IFREG         0o100000

%define PATH_MAX_LEN    4000            ; longest decoded request path
%define LINE_MAX_LEN    4096            ; longest request line we accept

; main.asm: settings shared with serve.asm
extern root_fd, timeout_s
extern listing_on                       ; 0: a directory without index.html is 403
extern log_fd                           ; where the log goes; -1: no log

; serve.asm
extern serve_client                     ; serve_client(fd, peer address)
