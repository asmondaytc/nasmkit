; sol3.asm - exercise 3: greatest common divisor, recursive (Euclid)
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

; gcd(a, b) = a if b == 0, else gcd(b, a mod b)
proc gcd, a, b
    .if qword [b] == 0
        return [a]
    .endif
    mov rax, [a]
    xor edx, edx
    div qword [b]
    invoke gcd, qword [b], rdx
endproc

_start:
    invoke gcd, 1071, 462
    print "gcd(1071, 462) = %d\n", rax
    invoke gcd, 17, 5
    print "gcd(17, 5) = %d\n", rax
    sys_exit 0
