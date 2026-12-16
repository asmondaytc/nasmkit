; errors.asm - lesson 7: what the kernel says when things go wrong
; Each call fails on purpose; eprint_errno turns -errno into words.

%include "io.inc"

section .text
global _start

_start:
    sys_open "no-such-file.txt", O_RDONLY
    mov rbx, rax                ; keep -errno: printing changes rax
    print_lit "open a missing file: rax = "
    print_sdec rbx
    print_lit " = "
    mov rax, rbx
    eprint_errno                ; (to stderr)
    eprint_lit 10

    sys_open "/", O_WRONLY      ; a directory cannot be opened for writing
    mov rbx, rax
    print_lit "open / for writing: rax = "
    print_sdec rbx
    print_lit " = "
    mov rax, rbx
    eprint_errno
    eprint_lit 10

    sys_close 999               ; no such file descriptor
    mov rbx, rax
    print_lit "close(999): rax = "
    print_sdec rbx
    print_lit " = "
    mov rax, rbx
    eprint_errno
    eprint_lit 10

    ; or_die: check and stop in one line
    sys_open "no-such-file.txt", O_RDONLY
    or_die "errors: cannot open no-such-file.txt"
    print_lit "not reached", 10
    sys_exit 0
