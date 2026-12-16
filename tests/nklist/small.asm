; small.asm - a small program for tools/nklist and the Lite XL machine-code
; column (tests/checks/nklist.sh, tests/lite-xl/listing_test.lua).
; The line numbers matter to those tests: add lines only at the end.
%include "fmt.inc"
%include "proc.inc"

section .data
greeting:   db "hi", 10
table:      dq 1, 2, 3
pad:        times 4 db 0

section .bss
scratch:    resq 2

section .text
global _start

proc add2, a, b
    mov rax, [a]
    add rax, [b]
    .if rax > 5
        inc rax
    .endif
endproc

_start:
    invoke add2, 4, 3
    mov rbx, rax
    print "sum=%d\n", rbx
    mov eax, 60
    xor edi, edi
    syscall
