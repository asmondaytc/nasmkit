; crash_test.asm - crash reports: run with segv / fpe / stack / abort (see run.sh)
%include "debug.inc"
%include "args.inc"
%include "str.inc"

section .text
global _start

proc find_item, list
    mov rbx, [list]
    mov rax, [rbx]              ; crashes when list is 0
endproc

proc lookup, key
    uses rbx
    invoke find_item, 0
endproc

proc divide, a, b
    mov rax, [a]
    cqo
    idiv qword [b]
endproc

proc forever, n
    mov rax, [n]
    inc rax
    invoke forever, rax         ; no end: the stack overflows
endproc

proc run
    arg 1
    mov rbx, rax
    str_eq rbx, "segv"
    .if rax
        invoke lookup, 7
    .endif
    str_eq rbx, "fpe"
    .if rax
        invoke divide, 10, 0
    .endif
    str_eq rbx, "stack"
    .if rax
        invoke forever, 0
    .endif
    mov rbx, 3
    assert rbx == 4, "rbx should be 4"
endproc

_start:
    args_init
    crash_report
    invoke run
    sys_exit 0
