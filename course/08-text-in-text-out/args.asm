; args.asm - lesson 8: the command line

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"

section .text
global _start

_start:
    args_init                   ; first thing: records argc, argv, environment
    print "%d arguments (counting the program itself)\n", qword [nk_argc]
    print "  arg 0 is the program's own path\n"
    mov rbx, 1
    .while rbx u< [nk_argc]
        arg rbx                 ; rax = argv[rbx]
        print "  arg %d: [%s]\n", rbx, rax
        inc rbx
    .endw
    env_get "NO_SUCH_VARIABLE_HERE"
    print "an unset variable gives %d\n", rax
    sys_exit 0
