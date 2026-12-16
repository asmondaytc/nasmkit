; vec_sort.asm - lesson 9: a growable array (vec) and insertion sort

%include "proc.inc"
%include "fmt.inc"
%include "vec.inc"

section .data
data:   dq 42, -7, 1000, 0, 13, -7, 5, 99, 3
ndata   equ ($ - data) / 8

section .bss
v:      resb Vec_size

section .text
global _start

proc show
    uses rbx
    xor ebx, ebx
    .while rbx u< [v + Vec.len]
        vec_at v, rbx
        print " %d", qword [rax]
        inc rbx
    .endw
    print "\n"
endproc

; insertion sort: take each item and move it left past every bigger one
proc sort
    uses rbx, r12, r13
    mov r12, [v + Vec.data]
    mov rbx, 1
    .while rbx u< [v + Vec.len]
        mov r13, [r12 + rbx*8]          ; the item to place
        mov rcx, rbx
        .while rcx > 0
            mov rax, [r12 + rcx*8 - 8]
            .break rax <= r13
            mov [r12 + rcx*8], rax      ; shift the bigger one right
            dec rcx
        .endw
        mov [r12 + rcx*8], r13
        inc rbx
    .endw
endproc

_start:
    vec_init v, 8
    xor ebx, ebx
    .while rbx < ndata
        vec_push v, qword [data + rbx*8]
        inc rbx
    .endw
    print "before:"
    invoke show
    invoke sort
    print "after: "
    invoke show
    print "%d items, room for %d\n", qword [v + Vec.len], qword [v + Vec.cap]
    vec_free v
    sys_exit 0
