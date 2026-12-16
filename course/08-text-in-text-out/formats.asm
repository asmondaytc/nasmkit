; formats.asm - lesson 8: what print can do

%include "fmt.inc"

section .data
pi:     dq 3.14159265358979

section .text
global _start

_start:
    mov rbx, 255
    print "decimal %d, unsigned %u, hex %x, HEX %X, octal %o, binary %b\n", rbx, rbx, rbx, rbx, rbx, rbx
    print "negative: %d   as unsigned: %u\n", -5, -5
    print "a character: %c, a string: %s\n", 'A', "hello"
    print "widths: [%5d] [%-5d] [%05d] [%+d]\n", 42, 42, 42, 42
    print "strings: [%10s] [%-10s] [%.3s]\n", "right", "left", "truncated"
    print "a double: %f  %.2f  %e\n", qword [pi], qword [pi], qword [pi]
    print "100%% sure, and \\n starts a new line\n"
    sys_exit 0
