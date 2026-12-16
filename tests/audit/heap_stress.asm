; heap_stress.asm - 200000 random alloc / zero-alloc / realloc / free on 512
; slots; every block is filled with its own tag byte and verified before it
; is freed or resized (catches overlap, lost data, free-list corruption)
%include "fmt.inc"
%include "heap.inc"
%include "str.inc"
%include "random.inc"
%define SLOTS 512
%define OPS   200000
section .bss
ptrs:  resq SLOTS
sizes: resq SLOTS
tags:  resq SLOTS
errors: resq 1
section .text
global _start

; random_size() -> rax: mostly small, sometimes medium, rarely big
proc random_size
    rand_range 100
    .if rax < 70
        rand_range 64
        inc rax
    .elseif rax < 95
        rand_range 4000
        inc rax
    .else
        rand_range 300000
        inc rax
    .endif
endproc

; fill(ptr, size, tag)
proc fill, p, size, tag
    mem_set qword [p], qword [tag], qword [size]
endproc

; check(ptr, n, tag) - the first n bytes all equal tag? (sampled for big blocks)
proc check, p, n, tag
    uses rbx, r12
    mov rbx, [p]
    xor r12d, r12d
    mov rcx, 1
    .if qword [n] u> 4096
        mov rcx, 61                     ; sample every 61st byte, plus the last
    .endif
    .while r12 u< [n]
        movzx eax, byte [rbx + r12]
        .if rax != [tag]
            inc qword [errors]
            eprint "heap: block %p corrupted at offset %d\n", rbx, r12
            return 0
        .endif
        add r12, rcx
    .endw
    mov rax, [n]
    .if rax != 0
        movzx eax, byte [rbx + rax - 1]
        .if rax != [tag]
            inc qword [errors]
            eprint "heap: block %p corrupted at its last byte\n", rbx
        .endif
    .endif
endproc

; sane(ptr, size) - 16-aligned, and mem_size >= size
proc sane, p, size
    mov rax, [p]
    test al, 15
    .if !zero
        inc qword [errors]
        eprint "heap: %p is not 16-byte aligned\n", rax
    .endif
    mem_size qword [p]
    .if rax u< [size]
        inc qword [errors]
        eprint "heap: mem_size %d < requested %d\n", rax, qword [size]
    .endif
endproc

_start:
    rand_seed 2024
    xor r12d, r12d                      ; operation count
    .while r12 < OPS
        rand_range SLOTS
        mov rbx, rax                    ; slot
        .if qword [ptrs + rbx*8] == 0
            invoke random_size
            mov r13, rax
            rand_range 4
            .if rax == 0                ; zeroed allocation: must read as 0
                mem_alloc_zero r13
                mov [ptrs + rbx*8], rax
                invoke check, rax, r13, 0
            .else
                mem_alloc r13
                mov [ptrs + rbx*8], rax
            .endif
            .if qword [ptrs + rbx*8] == 0
                eprint "heap: out of memory\n"
                sys_exit 2
            .endif
            mov [sizes + rbx*8], r13
            invoke sane, qword [ptrs + rbx*8], r13
            rand_range 255
            inc rax
            mov [tags + rbx*8], rax
            invoke fill, qword [ptrs + rbx*8], r13, rax
        .else
            invoke check, qword [ptrs + rbx*8], qword [sizes + rbx*8], qword [tags + rbx*8]
            rand_range 2
            .if rax == 0
                mem_free qword [ptrs + rbx*8]
                mov qword [ptrs + rbx*8], 0
            .else
                invoke random_size
                mov r13, rax
                mem_realloc qword [ptrs + rbx*8], r13
                .if rax == 0
                    eprint "heap: realloc failed\n"
                    sys_exit 2
                .endif
                mov [ptrs + rbx*8], rax
                mov r14, [sizes + rbx*8]    ; the kept part must be intact
                .if r13 u< r14
                    mov r14, r13
                .endif
                invoke check, rax, r14, qword [tags + rbx*8]
                mov [sizes + rbx*8], r13
                invoke sane, qword [ptrs + rbx*8], r13
                invoke fill, qword [ptrs + rbx*8], r13, qword [tags + rbx*8]
            .endif
        .endif
        inc r12
    .endw
    ; free everything that is left
    xor ebx, ebx
    .while rbx < SLOTS
        .if qword [ptrs + rbx*8] != 0
            invoke check, qword [ptrs + rbx*8], qword [sizes + rbx*8], qword [tags + rbx*8]
            mem_free qword [ptrs + rbx*8]
        .endif
        inc rbx
    .endw
    print "heap stress: %d operations, %d errors\n", OPS, qword [errors]
    .if qword [errors] != 0
        sys_exit 1
    .endif
    sys_exit 0
