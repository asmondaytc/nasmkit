; bad_rbp.asm - crashes with rbp holding an unmapped stack-like address:
; the crash report must still give the location
%include "io.inc"
%include "debug.inc"
section .text
global _start
_start:
    crash_report
    mov rbp, rsp
    add rbp, 0x100000
    and rbp, -8
    mov rax, [0]
    sys_exit 0
