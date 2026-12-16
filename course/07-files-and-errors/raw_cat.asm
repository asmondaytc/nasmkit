; raw_cat.asm - lesson 7: print a file using only system calls
;   raw_cat FILE
; Every step is checked by hand: a negative rax is -errno.

%include "syscalls.inc"

%define BUFSZ 4096

section .bss
buf:    resb BUFSZ

section .text
global _start

_start:
    mov rbx, [rsp]              ; argc
    cmp rbx, 2
    jb .usage
    mov rdi, [rsp + 16]         ; argv[1]: the file name

    ; open(name, O_RDONLY) -> rax = fd, or -errno
    sys_open rdi, O_RDONLY
    test rax, rax
    js .open_failed
    mov r12, rax                ; keep the fd in a callee-saved register

.read_more:
    sys_read r12, buf, BUFSZ    ; rax = bytes read, 0 at the end, or -errno
    test rax, rax
    jz .end_of_file
    js .read_failed
    sys_write STDOUT, buf, rax  ; (a short write is possible; see cat.asm)
    jmp .read_more

.end_of_file:
    sys_close r12
    sys_exit 0

.usage:
    eprint_lit "usage: raw_cat FILE", 10
    sys_exit 2
.open_failed:
    eprint_lit "raw_cat: cannot open the file", 10
    sys_exit 1
.read_failed:
    eprint_lit "raw_cat: read error", 10
    sys_exit 1
