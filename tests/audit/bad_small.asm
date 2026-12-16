; bad_small.asm - heap checks for small blocks; the argument picks the case:
;   reuse    free A, allocate 1000 blocks of the same size, free A again:
;            reported (A is still held back, not handed out)
;   written  free A, write to it, then free 2 MiB of other blocks so A
;            leaves the holding area: reported as written after mem_free
;   ok       many small blocks allocated, freed and reused: no report
; Run with NK_HEAP_DEBUG=1 these crash at the bad line instead:
;   written  -> SIGSEGV at the write
;   over     -> SIGSEGV writing just past a 40-byte block
%include "heap.inc"
%include "fmt.inc"
%include "args.inc"
%include "debug.inc"
section .text
global _start
_start:
    args_init
    crash_report
    arg 1
    mov rbx, rax
    str_eq rbx, "reuse"
    .if rax != 0
        mem_alloc 64
        mov r12, rax
        mem_free r12
        xor r13d, r13d
        .while r13 < 1000
            mem_alloc 64
            .if rax == r12
                eprint "A was handed out again\n"
            .endif
            inc r13
        .endw
        mem_free r12                    ; BUG on purpose
        sys_exit 0
    .endif
    str_eq rbx, "written"
    .if rax != 0
        mem_alloc 64
        mov r12, rax
        mem_free r12
        mov byte [r12 + 5], 1           ; BUG: use after free
        xor r13d, r13d
        .while r13 < 16384              ; 16384 x 128 bytes = 2 MiB
            mem_alloc 100
            mem_free rax
            inc r13
        .endw
        sys_exit 0
    .endif
    str_eq rbx, "over"
    .if rax != 0
        mem_alloc 40
        mov r12, rax
        mov byte [r12 + 48], 1          ; BUG: past the end (40 -> 48 rounded)
        sys_exit 0
    .endif
    ; ok: a normal workload must pass silently
    xor r13d, r13d
    .while r13 < 300000
        mem_alloc 24
        mov r12, rax
        mov qword [r12], r13
        mem_alloc 200
        mem_free rax
        mem_free r12
        inc r13
    .endw
    print "ok\n"
    sys_exit 0
