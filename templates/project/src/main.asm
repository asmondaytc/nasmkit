; main.asm - {{NAME}}: program entry

%include "proc.inc"
%include "fmt.inc"
%include "debug.inc"              ; crash_report, dump_regs, assert
%include "greet.inc"

section .rodata
cstr world, "world"

section .text
global _start

proc run, argc, argv
    uses rbx
    invoke greet, world
    mov rbx, [argv]
    mov rbx, [rbx]              ; argv[0], the program's path
    invoke count_chars, rbx, '/'
    print "argv[0] has %d slashes\n", rax
    return 0
endproc

_start:
    crash_report                ; crashes print file:line and callers
    mov rdi, [rsp]              ; argc
    lea rsi, [rsp + 8]          ; argv
    invoke run, rdi, rsi
    quit rax
