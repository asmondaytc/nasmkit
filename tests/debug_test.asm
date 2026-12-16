; debug_test.asm - dump_regs preserves everything; assert passes, then fails
%include "debug.inc"
%include "fmt.inc"
section .text
global _start
_start:
    mov rax, 0x1111
    mov rbx, 0x2222
    mov r15, -1
    cmp rax, rbx                  ; sets CF, SF
    dump_regs
    ; everything must be unchanged, including flags
    jnb .bad
    cmp rax, 0x1111
    jne .bad
    cmp r15, -1
    jne .bad
    print "registers and flags preserved\n"
    mov rbx, 5                    ; rbx: library calls preserve it (rcx not)
    assert rbx u< 10, "index in range"
    assert rbx == 5
    print "asserts passed\n"
    assert rbx > 7
    print "not reached\n"
    sys_exit 0
.bad:
    print "CLOBBERED\n"
    sys_exit 1
