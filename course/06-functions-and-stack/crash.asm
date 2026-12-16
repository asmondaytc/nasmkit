; crash.asm - a deliberate bug, and the report crash_report prints
;   (no .expected file: the report shows addresses that change per run)
%include "proc.inc"
%include "debug.inc"

section .text
global _start

proc last_item, list, count
    mov rax, [count]
    dec rax
    mov rcx, [list]
    mov rax, [rcx + rax*8]      ; reads list[count-1]
endproc

proc run
    invoke last_item, 0, 3      ; BUG: no list at all (address 0)
endproc

_start:
    crash_report
    invoke run
    sys_exit 0
