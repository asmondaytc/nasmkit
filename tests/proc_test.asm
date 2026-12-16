; proc_test.asm - proc/local/uses/return/invoke and .if/.while/.repeat
; output compared with proc_test.expected
%include "proc.inc"
%include "io.inc"

section .data
count:  dq 42                   ; a global named like a local below

section .text
global _start

proc sum6, a, b, c, d, e, f
    mov rax, [a]
    add rax, [b]
    add rax, [c]
    add rax, [d]
    add rax, [e]
    add rax, [f]
endproc

proc factorial, n               ; recursion: every call has its own frame
    .if qword [n] u<= 1
        return 1
    .endif
    mov rax, [n]
    dec rax
    invoke factorial, rax
    imul rax, [n]
endproc

proc classify, n
    .if qword [n] < 0
        print_lit "negative"
    .elseif qword [n] == 0
        print_lit "zero"
    .elseif qword [n] u< 10
        print_lit "small"
    .else
        print_lit "big"
    .endif
    print_nl
endproc

proc logic, x, y
    mov rax, [x]
    mov rdx, [y]
    .if rax > 0 && rdx > 0
        print_lit "both "
    .endif
    mov rax, [x]                        ; print_lit changed rax and rdx
    mov rdx, [y]
    .if rax == 0 || rdx == 0
        print_lit "some-zero "
    .endif
    mov rax, [x]                ; print_lit above overwrote rax
    .if rax
        print_lit "x-nonzero "
    .endif
    mov rax, [x]
    test rax, rax
    .if !zero
        print_lit "flag-nz "
    .endif
    print_nl
endproc

proc loops
    uses rbx, r12
    local count                 ; shadows the global "count" inside this proc
    mov qword [count], 0
    xor ebx, ebx
    .repeat                     ; nested loops: .break leaves the inner one
        xor r12d, r12d
        .while r12 < 10
            inc r12
            .break r12 > rbx
            inc qword [count]
        .endw
        inc rbx
    .until rbx == 4             ; 0+1+2+3 = 6 inner iterations counted
    return [count]
endproc

proc buffers
    uses rbx
    local before, buf:20, after
    mov qword [before], 0x1111
    mov qword [after], 0x2222
    lea rbx, [buf]
    mov ecx, 20                 ; fill exactly 20 bytes
.fill:
    mov byte [rbx + rcx - 1], 'x'
    dec ecx
    jnz .fill
    mov rax, [before]
    add rax, [after]            ; untouched by the buffer: 0x3333
    lea rdx, [buf]
    and rdx, 15                 ; buffers of 16+ bytes are 16-aligned
    add rax, rdx
endproc

proc keeps_rbx                  ; uses: callee-saved registers survive
    uses rbx, r15
    mov rbx, -1
    mov r15, -1
endproc

_start:
    invoke sum6, 1, 2, 3, 4, 5, 6
    print_udec rax
    print_nl
    invoke factorial, 10
    print_udec rax
    print_nl
    invoke classify, -5
    invoke classify, 0
    invoke classify, 7
    invoke classify, 70
    invoke logic, 3, 4
    invoke logic, 0, 4
    invoke loops
    print_udec rax
    print_nl
    invoke buffers
    print_hex rax
    print_nl
    mov rbx, 77
    mov r15, 88
    invoke keeps_rbx
    print_udec rbx
    print_lit " "
    print_udec r15
    print_nl
    print_udec qword [count]    ; names are gone after endproc: the global again
    print_nl
    mov rax, [a_label]          ; a 1-letter name used by procs, as a label
    print_udec rax
    print_nl
    sys_exit 0

section .data
a_label: dq 5
n:       dq 0                   ; "n" was a proc argument: free again here
