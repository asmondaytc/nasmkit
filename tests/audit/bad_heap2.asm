; bad_heap2.asm - free big A, allocate B, free A again: must be reported
; (before the quarantine, B could get A's pages and be freed by mistake)
%include "heap.inc"
%include "fmt.inc"
section .text
global _start
_start:
    mem_alloc 100000
    mov rbx, rax
    mem_free rbx
    mem_alloc 100000
    mov r12, rax
    .if r12 == rbx
        eprint "B reused A's address\n"
    .endif
    mem_free rbx
    sys_exit 0
