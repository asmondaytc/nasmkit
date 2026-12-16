; hello.asm - pure system calls, no libc. Linked with ld.
;   build: tools/nkbuild examples/hello.asm

%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start

_start:
    print_lit "Hello from NASM on Linux x86-64!", 10

    print_lit "My PID is "
    sys_getpid
    print_udec rax
    print_lit 10

    ; argc is at [rsp] on entry to _start
    print_lit "I was given "
    mov rax, [rsp]
    dec rax
    print_udec rax
    print_lit " argument(s).", 10

    sys_exit 0
