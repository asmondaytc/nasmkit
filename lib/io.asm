; =============================================================================
;  lib/io.asm - number/string output, parsing, errors for io.inc    (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi, rdx; result rax; rbx, rbp, r12-r15 preserved.
;  Only system calls are used: works with or without libc.
; =============================================================================

%include "syscalls.inc"

section .rodata
hexdigits: db "0123456789abcdef"

; errno -> message table: dq errno, dq string ; terminated by errno 0
%macro errmsg 2
  [section .rodata]
  %%s: db %2, 0
  [section .data.rel.ro]
  dq %1, %%s
%endmacro
section .data.rel.ro
errno_table:
errmsg EPERM,        "Operation not permitted"
errmsg ENOENT,       "No such file or directory"
errmsg EINTR,        "Interrupted system call"
errmsg EIO,          "Input/output error"
errmsg EBADF,        "Bad file descriptor"
errmsg ECHILD,       "No child processes"
errmsg EAGAIN,       "Resource temporarily unavailable"
errmsg ENOMEM,       "Cannot allocate memory"
errmsg EACCES,       "Permission denied"
errmsg EFAULT,       "Bad address"
errmsg EEXIST,       "File exists"
errmsg ENOTDIR,      "Not a directory"
errmsg EISDIR,       "Is a directory"
errmsg EINVAL,       "Invalid argument"
errmsg EMFILE,       "Too many open files"
errmsg ENOSPC,       "No space left on device"
errmsg EPIPE,        "Broken pipe"
errmsg ENOSYS,       "Function not implemented"
errmsg EADDRINUSE,   "Address already in use"
errmsg ECONNRESET,   "Connection reset by peer"
errmsg ETIMEDOUT,    "Connection timed out"
errmsg ECONNREFUSED, "Connection refused"
errmsg ESRCH,        "No such process"
errmsg ENXIO,        "No such device or address"
errmsg E2BIG,        "Argument list too long"
errmsg ENOEXEC,      "Exec format error"
errmsg ENOTBLK,      "Block device required"
errmsg EBUSY,        "Device or resource busy"
errmsg EXDEV,        "Invalid cross-device link"
errmsg ENODEV,       "No such device"
errmsg ENFILE,       "Too many open files in system"
errmsg ENOTTY,       "Inappropriate ioctl for device"
errmsg ETXTBSY,      "Text file busy"
errmsg EFBIG,        "File too large"
errmsg ESPIPE,       "Illegal seek"
errmsg EROFS,        "Read-only file system"
errmsg EMLINK,       "Too many links"
errmsg EDOM,         "Numerical argument out of domain"
errmsg ERANGE,       "Numerical result out of range"
errmsg EDEADLK,      "Resource deadlock avoided"
errmsg ENAMETOOLONG, "File name too long"
errmsg ENOLCK,       "No locks available"
errmsg ENOTEMPTY,    "Directory not empty"
errmsg ELOOP,        "Too many levels of symbolic links"
errmsg ENOTSOCK,     "Socket operation on non-socket"
errmsg EDESTADDRREQ, "Destination address required"
errmsg EMSGSIZE,     "Message too long"
errmsg EPROTOTYPE,   "Protocol wrong type for socket"
errmsg ENOPROTOOPT,  "Protocol not available"
errmsg EPROTONOSUPPORT, "Protocol not supported"
errmsg EOPNOTSUPP,   "Operation not supported"
errmsg EAFNOSUPPORT, "Address family not supported by protocol"
errmsg EADDRNOTAVAIL, "Cannot assign requested address"
errmsg ENETDOWN,     "Network is down"
errmsg ENETUNREACH,  "Network is unreachable"
errmsg ECONNABORTED, "Software caused connection abort"
errmsg ENOBUFS,      "No buffer space available"
errmsg EISCONN,      "Transport endpoint is already connected"
errmsg ENOTCONN,     "Transport endpoint is not connected"
errmsg EHOSTUNREACH, "No route to host"
errmsg EALREADY,     "Operation already in progress"
errmsg EINPROGRESS,  "Operation now in progress"
section .data.rel.ro
dq 0, unknown_err
section .rodata
unknown_err: db "Unknown error", 0
errno_open:  db " (errno "
errno_open_len equ $ - errno_open

section .bss

section .data
; Called (if non-zero) by nk_exit / die / fail before the process ends.
; term_raw sets it so the terminal is restored on an error exit.
nk_exit_hook: dq 0

section .text
global nk_utoa, nk_strlen, nk_fput_udec, nk_fput_sdec, nk_fput_hex
global nk_fput_cstr, nk_parse_udec, nk_errno_str, nk_die_errno
global nk_exit, nk_exit_hook, nk_leave_screen, nk_is_tty

; -----------------------------------------------------------------------------
; nk_utoa - write unsigned decimal of rax at [rdi]   (internal convention)
;   in:  rax = value, rdi = destination
;   out: rdi = one past the last digit written
;   clobbers rax, rcx, rdx, rsi
; -----------------------------------------------------------------------------
nk_utoa:
    push rbx
    mov rbx, rsp
    sub rsp, 32                 ; scratch: digits are built backwards
    mov rsi, rbx
    mov ecx, 10
.digit:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz .digit
.copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    cmp rsi, rbx
    jne .copy
    mov rsp, rbx
    pop rbx
    ret

; write the bytes from rsi up to rdi to fd ebx   (internal)
; The number routines build their text in a buffer on their own stack, not
; in a shared one, so threads can print numbers at the same time.
flush_io_buf:
    mov rdx, rdi
    sub rdx, rsi
    mov edi, ebx
    mov eax, SYS_write
    syscall
    ret

; -----------------------------------------------------------------------------
; nk_fput_udec(fd, value)            unsigned decimal
; -----------------------------------------------------------------------------
nk_fput_udec:
    push rbx
    sub rsp, 48
    mov ebx, edi
    mov rax, rsi
    mov rdi, rsp
    call nk_utoa
    mov rsi, rsp
    call flush_io_buf
    add rsp, 48
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_fput_sdec(fd, value)            signed decimal
; -----------------------------------------------------------------------------
nk_fput_sdec:
    push rbx
    sub rsp, 48
    mov ebx, edi
    mov rdi, rsp
    test rsi, rsi
    jns .pos
    mov byte [rdi], '-'
    inc rdi
    neg rsi
.pos:
    mov rax, rsi
    call nk_utoa
    mov rsi, rsp
    call flush_io_buf
    add rsp, 48
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_fput_hex(fd, value, min_digits)  "0x" + hex, zero-padded to min_digits
; -----------------------------------------------------------------------------
nk_fput_hex:
    push rbx
    sub rsp, 48
    mov ebx, edi
    mov rax, rsi
    mov rcx, rdx
    cmp rcx, 16
    jbe .w_ok
    mov ecx, 16
.w_ok:
    lea r10, [hexdigits]
    lea rdi, [rsp + 40]         ; end of output; digits built backwards
    mov r8, rdi
.digit:
    mov edx, eax
    and edx, 15
    mov dl, [r10 + rdx]
    dec r8
    mov [r8], dl
    shr rax, 4
    dec rcx
    test rax, rax
    jnz .digit
    test rcx, rcx
    jg .digit                   ; pad with zeros up to min_digits
    sub r8, 2
    mov word [r8], "0x"
    mov rsi, r8
    mov rdx, rdi
    sub rdx, r8
    mov edi, ebx
    mov eax, SYS_write
    syscall
    add rsp, 48
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_strlen(ptr) -> rax                  modifies only rax (and flags)
;   SSE2, 16 bytes per step. Every load is a 16-byte ALIGNED block, and an
;   aligned block never crosses a page boundary (4096 is a multiple of 16),
;   so the bytes read after the NUL are on the same page as the NUL itself:
;   it cannot touch an unmapped page. The bytes of the first block that lie
;   before ptr are masked off. xmm0 and xmm1 are saved in the red zone, so
;   the xmm registers keep their values as the macros promise.
; -----------------------------------------------------------------------------
nk_strlen:
    movdqu [rsp - 16], xmm0
    movdqu [rsp - 32], xmm1
    mov [rsp - 40], rcx
    mov [rsp - 48], rdx
    pxor xmm0, xmm0                     ; 16 zero bytes to compare with
    mov rax, rdi
    and rax, -16                        ; the aligned block holding ptr[0]
    mov ecx, edi
    and ecx, 15                         ; bytes of that block before ptr
    movdqa xmm1, [rax]
    pcmpeqb xmm1, xmm0                  ; 0xFF where a byte is 0
    pmovmskb edx, xmm1                  ; one bit per byte
    shr edx, cl                         ; forget the bytes before ptr
    test edx, edx
    jnz .first
.scan:
    add rax, 16
    movdqa xmm1, [rax]
    pcmpeqb xmm1, xmm0
    pmovmskb edx, xmm1
    test edx, edx
    jz .scan
    bsf edx, edx                        ; index of the first 0 in the block
    add rax, rdx
    sub rax, rdi                        ; length = address of the NUL - ptr
    jmp .end
.first:
    bsf eax, edx                        ; already counted from ptr
.end:
    movdqu xmm0, [rsp - 16]
    movdqu xmm1, [rsp - 32]
    mov rcx, [rsp - 40]
    mov rdx, [rsp - 48]
    ret

; -----------------------------------------------------------------------------
; nk_fput_cstr(fd, ptr)              NUL-terminated string
; -----------------------------------------------------------------------------
nk_fput_cstr:
    push rbx
    mov ebx, edi
    mov rdi, rsi
    call nk_strlen
    mov rdx, rax
    mov rsi, rdi
    mov edi, ebx
    mov eax, SYS_write
    syscall
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_parse_udec(ptr) -> rax = value, rdx = first non-digit
;   No digits at all: rax = 0 and rdx = ptr (compare to detect).
; -----------------------------------------------------------------------------
nk_parse_udec:
    xor eax, eax
    mov rdx, rdi
.next:
    movzx ecx, byte [rdx]
    sub ecx, '0'
    cmp ecx, 9
    ja .done
    imul rax, rax, 10
    add rax, rcx
    inc rdx
    jmp .next
.done:
    ret

; -----------------------------------------------------------------------------
; nk_errno_str(errno) -> rax = message (NUL-terminated); errno positive
; -----------------------------------------------------------------------------
nk_errno_str:
    lea rax, [errno_table]
.next:
    mov rcx, [rax]
    test rcx, rcx
    jz .found
    cmp rcx, rdi
    je .found
    add rax, 16
    jmp .next
.found:
    mov rax, [rax + 8]
    ret

; -----------------------------------------------------------------------------
; nk_is_tty(fd) -> rax = 1 if fd is a terminal, else 0 (asks with the TCGETS
;   ioctl, like isatty(3): a file, a pipe, /dev/null or a closed fd give 0)
; -----------------------------------------------------------------------------
nk_is_tty:
    sub rsp, 72                         ; struct termios (60 bytes), aligned
    mov esi, 0x5401                     ; TCGETS
    mov rdx, rsp
    mov eax, SYS_ioctl
    syscall
    add rsp, 72
    test rax, rax
    sete al
    movzx eax, al
    ret

; -----------------------------------------------------------------------------
; nk_die_errno(errno) - "<message> (errno N)\n" to stderr, exit status 1
; -----------------------------------------------------------------------------
nk_die_errno:
    mov rbx, rdi                ; never returns: no need to preserve rbx
    call nk_errno_str
    mov edi, STDERR
    mov rsi, rax
    call nk_fput_cstr
    mov edi, STDERR
    lea rsi, [errno_open]
    mov edx, errno_open_len
    mov eax, SYS_write
    syscall
    mov edi, STDERR
    mov rsi, rbx
    call nk_fput_udec
    push `)\n`
    mov edi, STDERR
    mov rsi, rsp
    mov edx, 2
    mov eax, SYS_write
    syscall
    mov edi, 1
    ; fall through into nk_exit

; -----------------------------------------------------------------------------
; nk_exit(status) - run nk_exit_hook (if set), then exit_group(status)
; -----------------------------------------------------------------------------
nk_exit:
    mov rbx, rdi                ; never returns: rbx need not be preserved
    mov rax, [nk_exit_hook]
    test rax, rax
    jz .exit
    and rsp, -16
    call rax
.exit:
    mov rdi, rbx
    mov eax, SYS_exit_group
    syscall

; -----------------------------------------------------------------------------
; nk_leave_screen() - run nk_exit_hook now (a full-screen program gives the
;   terminal back), and clear it so it does not run twice. die and fail call
;   this before printing, so their message lands on the normal screen and
;   stays visible. Any stack alignment; clobbers caller-saved registers.
; -----------------------------------------------------------------------------
nk_leave_screen:
    mov rax, [nk_exit_hook]
    test rax, rax
    jz .none
    mov qword [nk_exit_hook], 0
    push rbp
    mov rbp, rsp
    and rsp, -16
    call rax
    leave
.none:
    ret
