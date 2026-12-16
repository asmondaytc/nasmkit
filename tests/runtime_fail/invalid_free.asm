%include "heap.inc"
section .data
x: dq 0, 0, 0
section .text
global _start
_start:
    lea rbx, [x + 16]
    mem_free rbx
    sys_exit 0
