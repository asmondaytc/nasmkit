; sol3_copy.asm - lesson 7, exercise 3: copy FROM TO
; Reads FROM whole, writes it to TO, reports the size, and checks the copy
; by reading it back and comparing.

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .text
global _start

_start:
    args_init
    arg 2
    .if rax == 0
        fail "usage: copy FROM TO"
    .endif
    mov r15, rax                ; TO
    arg 1
    mov r14, rax                ; FROM
    read_file r14
    or_die "copy: cannot read the source"
    mov r12, rax                ; data
    mov r13, rdx                ; size
    write_file r15, r12, r13
    or_die "copy: cannot write the copy"
    print "copied %d bytes from %s to %s\n", r13, r14, r15
    read_file r15               ; check it
    or_die "copy: cannot read the copy back"
    mov rbx, rax
    .if rdx != r13
        fail "copy: the copy has a different size"
    .endif
    mem_eq rbx, r12, r13
    .if rax
        print "the copy is identical\n"
    .else
        print "the copy differs!\n"
    .endif
    free_file rbx
    free_file r12
    sys_exit 0
