; inspect.asm - a program for the nkgdb tests (tests/checks/nkgdb.sh):
; registers, a string, heap blocks in every state, a Vec and a Map.
; The tests stop at the lines marked "STOP:" - keep those markers.
%include "io.inc"
%include "heap.inc"
%include "vec.inc"
%include "map.inc"
%include "proc.inc"

section .rodata
cstr greeting, "Hi", 9, "there", 10

section .bss
nums:   resb Vec_size
ages:   resb Map_size
early:  resq 1                  ; a small block freed first (ends up on a free list)
live:   resq 1                  ; a live small block
held:   resq 1                  ; a freed small block, still held back
dirty:  resq 1                  ; a freed small block written after the free

section .text
global _start

proc add_ages
    map_set ages, "alice", 31
    map_set ages, "bob", 27
    return
endproc

_start:
    mov rbx, 42                         ; STOP: regs
    mov r12, -1
    mov r13, rbx
    print_lit "start", 10
    mem_alloc 200                       ; class 4 (129..256 bytes)
    mov [early], rax
    mem_free qword [early]
    ; push it out of the holding area: free 600 blocks of 2048 bytes
    mov r14, 600
.more:
    mem_alloc 2000
    mem_free rax
    dec r14
    jnz .more
    mem_alloc 100                       ; class 3
    mov [live], rax
    mem_alloc 24                        ; class 1
    mov [held], rax
    mem_free qword [held]
    mem_alloc 24
    mov [dirty], rax
    mem_free qword [dirty]
    mov rax, [dirty]
    mov byte [rax + 5], 0x41            ; a write after the free
    vec_init nums, 8
    vec_push nums, 10
    vec_push nums, -20
    vec_push nums, 30
    map_init ages
    call add_ages                       ; STOP: macro
    print_lit "done", 10                ; STOP: after
    sys_exit 0
