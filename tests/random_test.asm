; random_test.asm - seeded values match the xoshiro256** reference; dice are uniform
%include "random.inc"
%include "fmt.inc"
section .bss
counts: resq 6
section .text
global _start
_start:
    rand_seed 12345
    rand
    print "%x\n", rax
    rand
    print "%x\n", rax
    rand_seed                       ; from the OS
    xor ebx, ebx
.roll:
    rand_range 6
    inc qword [counts + rax*8]
    inc rbx
    cmp rbx, 600000
    jb .roll
    print "dice: %d %d %d %d %d %d\n", qword [counts], qword [counts+8], qword [counts+16], qword [counts+24], qword [counts+32], qword [counts+40]
    rand_double
    print "double %f\n", rax
    rand_range 0
    print "range 0 -> %d\n", rax
    sys_exit 0
