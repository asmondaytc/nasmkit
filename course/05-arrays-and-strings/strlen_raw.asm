; strlen_raw.asm - the length of a NUL-terminated string, by hand
%include "fmt.inc"

section .rodata
text: db "count my letters", 0

section .text
global _start

_start:
    lea rsi, [text]
    xor ecx, ecx                ; length so far
.scan:
    cmp byte [rsi + rcx], 0     ; the terminating zero byte?
    je .done
    inc rcx
    jmp .scan
.done:
    mov rbx, rcx
    print "by hand: %d\n", rbx
    strlen text                 ; the same with the io.inc macro
    print "strlen:  %d\n", rax
    sys_exit 0
