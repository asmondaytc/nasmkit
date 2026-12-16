; sol2_count.asm - lesson 7, exercise 2: count the lines of several files
;   count FILE...    one line per file; a file that cannot be read gets an
;                    error message, the others are still counted; the exit
;                    status is 1 if any file failed

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
cursor: resq 1
status: resq 1

section .text
global _start

_start:
    args_init
    mov rbx, 1                  ; argument index
    .while rbx u< [nk_argc]
        arg rbx
        mov r12, rax            ; file name
        read_file r12
        .if rax < 0
            mov r13, rax        ; -errno (print would overwrite rax)
            eprint "count: %s: ", r12
            mov rax, r13
            eprint_errno
            eprint "\n"
            mov qword [status], 1
        .else
            mov r13, rax
            mov [cursor], rax
            xor r14d, r14d
            .while 1
                next_line cursor
                .break rax == 0
                inc r14
            .endw
            print "%6d  %s\n", r14, r12
            free_file r13
        .endif
        inc rbx
    .endw
    quit qword [status]
