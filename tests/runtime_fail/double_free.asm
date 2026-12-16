%include "heap.inc"
section .text
global _start
_start:
    mem_alloc 32
    mov rbx, rax
    mem_free rbx
    mem_free rbx
    sys_exit 0
