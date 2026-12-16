; sol1_head.asm - lesson 7, exercise 1: head N FILE
; Prints the first N lines of FILE. Reads with the buffered line reader,
; so a huge file is never read further than needed.

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size

section .text
global _start

_start:
    args_init
    arg 2
    .if rax == 0
        fail "usage: head N FILE"
    .endif
    sys_open rax, O_RDONLY
    or_die "head: cannot open the file"
    mov r12, rax                ; fd
    arg 1
    parse_udec rax              ; N (0 if not a number)
    mov r13, rax
    reader_init rd, r12
    xor ebx, ebx
    .while rbx u< r13
        read_line rd            ; rax = line, rdx = length, rcx = 1 if \n
        .break rax == 0
        .if rax < 0
            die "head: read error"
        .endif
        print "%S\n", rax, rdx
        inc rbx
    .endw
    sys_close r12
    sys_exit 0
