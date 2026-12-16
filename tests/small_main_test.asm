; small_main_test.asm - thread.inc in a libc program (main): parallel_for on
; every CPU and thread_start/thread_join, the threads running kit code only
; (the heap, print into a buffer, atomics, a mutex), while the main thread
; calls the C library (printf, malloc) before, between and after. Run by
; tests/checks/small.sh: prints "sum ok, heap ok, buffers ok, thread ok".
%include "thread.inc"
%include "heap.inc"
%include "fmt.inc"
%include "ccall.inc"
%include "str.inc"

%define N 200000

extern printf, malloc, free

section .bss
sum:      resq 1
heapbad:  resq 1
textbad:  resq 1
mtx:      resd 1
locked:   resq 1

section .rodata
fmt_c:    db "C says %s (%ld threads)", 10, 0
s_before: db "before", 0
s_after:  db "after", 0

section .text
global main

; work(i, ctx): a heap block, a formatted number, atomics and a lock
proc work, i, ctx
    uses rbx, r12
    local text:32
    mov rax, [i]
    atomic_add sum, rax
    mov rbx, [i]
    and rbx, 255
    add rbx, 1
    mem_alloc rbx
    mov r12, rax
    .if r12 == 0
        atomic_inc heapbad
        return
    .endif
    mem_set r12, 0x5A, rbx
    .if byte [r12 + rbx - 1] != 0x5A
        atomic_inc heapbad
    .endif
    mem_free r12
    lea rbx, [text]
    sprint rbx, 32, "%d", qword [i]
    parse_udec rbx
    .if rax != qword [i]
        atomic_inc textbad
    .endif
    mutex_lock mtx
    inc qword [locked]
    mutex_unlock mtx
endproc

; one thread of its own: returns 42 after a heap round trip
proc single, arg
    mem_alloc 1000
    mem_free rax
    mov rax, [arg]
endproc

main:
    push rbx
    push r12
    push r13
    ccall printf, fmt_c, s_before, 0
    parallel_for N, work, 0
    mov rbx, rax                        ; threads used
    ccall malloc, 100                   ; C's heap, between the threads' runs
    mov r12, rax
    ccall free, r12
    thread_start single, 42
    thread_join rax
    mov r13, rax
    ccall printf, fmt_c, s_after, rbx
    mov rax, N * (N - 1) / 2
    .if rax == qword [sum] && qword [locked] == N
        print "sum ok, "
    .else
        print "sum WRONG: %d, locked %d, ", qword [sum], qword [locked]
    .endif
    .if qword [heapbad] == 0
        print "heap ok, "
    .else
        print "heap WRONG, "
    .endif
    .if qword [textbad] == 0
        print "buffers ok, "
    .else
        print "buffers WRONG, "
    .endif
    .if r13 == 42
        print "thread ok\n"
    .else
        print "thread WRONG\n"
    .endif
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
