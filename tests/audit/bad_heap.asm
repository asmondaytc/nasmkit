; bad_heap.asm - frees a big block twice: must be reported, not crash
%include "heap.inc"
%include "debug.inc"
section .text
global _start
_start:
    crash_report
    mem_alloc 100000
    mov rbx, rax
    mem_free rbx
    mem_free rbx
    sys_exit 0
