; bad_heap3.asm - heap checks for big blocks; the argument picks the case:
;   late   free A, then 20000 other big blocks come and go, free A again:
;          must be reported as a double free
;   use    write to a freed big block: must crash at once (SIGSEGV)
;   over   write one byte past the end of a big block's pages: must crash
;          (the guard page)
;   maps   20000 big alloc/free (none kept): the number of memory mappings
;          stays small; prints it
%include "heap.inc"
%include "fmt.inc"
%include "args.inc"
%include "file.inc"
%include "debug.inc"
section .bss
mapsbuf: resb 1
section .text
global _start
_start:
    args_init
    crash_report
    arg 1
    mov rbx, rax
    str_eq rbx, "late"
    .if rax != 0
        mem_alloc 100000
        mov r12, rax
        mem_free r12
        xor r13d, r13d
        .while r13 < 20000
            mem_alloc 100000
            mem_free rax
            inc r13
        .endw
        mem_free r12                    ; BUG on purpose
        sys_exit 0
    .endif
    str_eq rbx, "use"
    .if rax != 0
        mem_alloc 100000
        mov r12, rax
        mem_free r12
        mov byte [r12 + 10], 1          ; BUG: use after free
        sys_exit 0
    .endif
    str_eq rbx, "over"
    .if rax != 0
        mem_alloc 4096 - 16             ; exactly one page with the header
        mov r12, rax
        mem_size r12
        mov byte [r12 + rax], 1         ; BUG: one past the end
        sys_exit 0
    .endif
    ; maps
    xor r13d, r13d
    .while r13 < 20000
        mem_alloc 100000
        mem_free rax
        inc r13
    .endw
    read_file "/proc/self/maps"
    xor ecx, ecx
    xor ebx, ebx
    .while rcx < rdx
        .if byte [rax + rcx] == 10
            inc rbx
        .endif
        inc rcx
    .endw
    print "%d\n", rbx
    sys_exit 0
