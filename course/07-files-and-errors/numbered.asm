; numbered.asm - lesson 7: a whole file in memory, line by line
;   numbered FILE      prints the file with line numbers

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
cursor: resq 1

section .text
global _start

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: numbered FILE"
    .endif
    read_file rax               ; rax = text (NUL-terminated), rdx = size
    or_die "numbered: cannot read the file"
    mov r12, rax                ; keep the buffer to free it later
    mov [cursor], rax
    xor ebx, ebx                ; line number
    .while 1
        next_line cursor        ; rax = line, rdx = its length
        .break rax == 0
        inc rbx
        print "%3d  %S\n", rbx, rax, rdx
    .endw
    free_file r12
    sys_exit 0
