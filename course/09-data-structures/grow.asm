; grow.asm - lesson 9: a buffer that grows as needed (mem_alloc, mem_realloc)
; Stores the squares 1, 4, 9, ... in a heap block that doubles in size
; whenever it is full.

%include "proc.inc"
%include "fmt.inc"
%include "heap.inc"

section .text
global _start

_start:
    mov r14, 4                  ; capacity, in numbers
    mov rax, r14
    shl rax, 3                  ; bytes
    mem_alloc rax
    .if rax == 0
        fail "out of memory"
    .endif
    mov r12, rax                ; the block
    xor ebx, ebx                ; how many stored
    .while rbx < 1000
        .if rbx == r14          ; full: double it
            shl r14, 1
            mov rax, r14
            shl rax, 3
            mem_realloc r12, rax        ; may move: use the new address
            .if rax == 0
                fail "out of memory"
            .endif
            mov r12, rax
            print "grew to %d numbers\n", r14
        .endif
        lea rax, [rbx + 1]
        imul rax, rax
        mov [r12 + rbx*8], rax
        inc rbx
    .endw
    ; the contents survived every move
    xor eax, eax
    xor ecx, ecx
    .while rcx < rbx
        add rax, [r12 + rcx*8]
        inc rcx
    .endw
    mov r13, rax
    mem_size r12
    print "%d squares, sum %d, block holds %d bytes\n", rbx, r13, rax
    mem_free r12
    sys_exit 0
