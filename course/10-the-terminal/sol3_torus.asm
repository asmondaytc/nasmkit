; sol3_torus.asm - lesson 10, exercise 3: Life on a board without edges
; The right edge joins the left one and the bottom joins the top (a torus),
; so a glider flies on forever.   sol3_torus --steps N

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

%define W 10
%define H 8

section .bss
cells:  resb W * H
next:   resb W * H
line:   resb W + 1

section .text
global _start

; wrap(v, size) -> rax = v moved into 0 .. size-1 (v may be -1 or size)
proc wrap, v, size
    mov rax, [v]
    .if rax < 0
        add rax, [size]
    .elseif rax >= [size]
        sub rax, [size]
    .endif
endproc

proc neighbours, x, y
    uses rbx, r12, r13, r14
    xor ebx, ebx
    mov r12, -1
    .while r12 <= 1
        mov r13, -1
        .while r13 <= 1
            .if r12 != 0 || r13 != 0
                mov rax, [y]
                add rax, r12
                invoke wrap, rax, H
                imul r14, rax, W
                mov rax, [x]
                add rax, r13
                invoke wrap, rax, W
                add r14, rax
                movzx eax, byte [cells + r14]
                add rbx, rax
            .endif
            inc r13
        .endw
        inc r12
    .endw
    return rbx
endproc

proc step
    uses rbx, r12, r13
    xor r12d, r12d
    .while r12 < H
        xor ebx, ebx
        .while rbx < W
            invoke neighbours, rbx, r12
            imul r13, r12, W
            add r13, rbx
            mov cl, 0
            .if rax == 3
                mov cl, 1                       ; born or survives
            .elseif rax == 2 && byte [cells + r13] == 1
                mov cl, 1                       ; survives
            .endif
            mov [next + r13], cl
            inc rbx
        .endw
        inc r12
    .endw
    mem_copy cells, next, W * H
endproc

proc show
    uses rbx, r12
    xor r12d, r12d
    .while r12 < H
        xor ebx, ebx
        .while rbx < W
            imul rax, r12, W
            add rax, rbx
            mov cl, '.'
            .if byte [cells + rax] != 0
                mov cl, '#'
            .endif
            mov [line + rbx], cl
            inc rbx
        .endw
        mov byte [line + W], 10
        sys_write STDOUT, line, W + 1
        inc r12
    .endw
endproc

_start:
    args_init
    mov byte [cells + 0 * W + 1], 1     ; a glider in the top-left corner
    mov byte [cells + 1 * W + 2], 1
    mov byte [cells + 2 * W + 0], 1
    mov byte [cells + 2 * W + 1], 1
    mov byte [cells + 2 * W + 2], 1
    arg 2
    .if rax == 0
        fail "usage: sol3_torus --steps N"
    .endif
    parse_udec rax
    mov rbx, rax
    .while rbx > 0
        invoke step
        dec rbx
    .endw
    invoke show
    sys_exit 0
