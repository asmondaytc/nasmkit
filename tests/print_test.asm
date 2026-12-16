; print_test.asm - fmt.inc formatting; output compared with print_test.expected
%include "fmt.inc"
section .data
pi:     dq 3.14159265358979
big:    dq 1.5e20
neg:    dq -0.000123456
half:   dq 0.5
nine:   dq 9.9999999
cstr name, "nasmkit"
section .bss
buf:    resb 32
section .text
global _start
_start:
    print "plain line\n"
    print "%d %d %u %x %X %o %b\n", 42, -42, -1, 255, 255, 8, 5
    print "[%5d] [%-5d] [%05d] [%+d] [% d] [%.3d]\n", 42, 42, 42, 42, 42, 7
    print "[%s] [%10s] [%-10s] [%.3s] [%c%c]\n", name, name, name, name, 'h', 'i'
    print "[%S] [%p] [100%%]\n", name, 4, 0x401000
    print "%f %.2f %.0f %e\n", qword [pi], qword [pi], qword [pi], qword [pi]
    print "%f %e %.3e %f\n", qword [big], qword [neg], qword [neg], qword [nine]
    print "[%8.3f] [%-8.2f] [%08.3f] [%+.1f] [%.0f]\n", qword [pi], qword [pi], qword [neg], qword [pi], qword [half]
    print "%d %s\n", 1
    sprint buf, 32, "x=%d y=%s", 123, name
    mov rbx, rax
    print "sprint -> [%s] len %d\n", buf, rbx
    sprint buf, 8, "%s-%s", name, name
    mov rbx, rax
    print "cut -> [%s] full len %d\n", buf, rbx
    mov rdx, name                ; format/args in the registers the macro uses
    mov rdi, 7
    print "rdx:%s rdi:%d\n", rdx, rdi
    sys_exit 0
