; spawn_main_test.asm - spawn.inc in a libc program (main), with and
; without args_init_main. Run by tests/checks/spawn.sh.
%include "spawn.inc"
%include "args.inc"
%include "fmt.inc"

def_argv a_printenv, "printenv", "NKSPAWN_X"
def_argv a_false, "false"

section .bss
buf: resb 64

section .text
global main
main:
    push rbx
    mov rbx, rdi                        ; argc: 2 = use args_init_main
    cmp rbx, 2
    jb .capture
    args_init_main
.capture:
    run_capture a_printenv, buf, 64
    print "main: %d [%S]", rax, buf, rdx
    run a_false
    print "false: %d\n", rax
    xor eax, eax
    pop rbx
    ret
