; {{NAME}}.asm - structured program: procedures, .if/.while (no libc)

%include "proc.inc"
%include "io.inc"
%include "debug.inc"              ; crash_report, dump_regs, assert

section .data

section .bss

section .text
global _start

; count_down(from) - print from, from-1, ..., 1
proc count_down, from
    uses rbx
    mov rbx, [from]
    .while rbx > 0
        print_udec rbx
        print_lit " "
        dec rbx
    .endw
    print_nl
endproc

; run(argc, argv) -> exit status
proc run, argc, argv
    .if qword [argc] > 1
        print_lit "{{NAME}}: called with arguments", 10
    .endif
    invoke count_down, 5
    return 0
endproc

_start:
    crash_report                ; crashes print file:line and callers
    mov rdi, [rsp]              ; argc
    lea rsi, [rsp + 8]          ; argv
    invoke run, rdi, rsi
    quit rax                    ; exit with run's result (runs cleanup)
