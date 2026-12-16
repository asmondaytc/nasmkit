; sum.asm - lesson 14: add up an int32 array four at a time
; The main loop handles 4 elements per step; a scalar loop does the last
; 0-3 ("the tail"); a horizontal sum adds the 4 lanes at the end.
%include "fmt.inc"

COUNT equ 103                           ; not a multiple of 4, on purpose

section .bss
numbers: resd COUNT

section .text
global _start

_start:
    ; fill: numbers[i] = i * 7 - 300
    xor ecx, ecx
.fill:
    imul eax, ecx, 7
    sub eax, 300
    mov [numbers + rcx*4], eax
    inc ecx
    cmp ecx, COUNT
    jb .fill

    ; --- scalar: one element per step ---
    xor eax, eax
    xor ecx, ecx
.scalar:
    add eax, [numbers + rcx*4]
    inc ecx
    cmp ecx, COUNT
    jb .scalar
    movsxd rbx, eax
    print "scalar sum: %d\n", rbx

    ; --- SSE2: four lanes, each a running sum ---
    pxor xmm0, xmm0                     ; {0, 0, 0, 0}
    xor ecx, ecx
    mov edx, COUNT & ~3                 ; elements the vector loop handles: 100
.vector:
    cmp ecx, edx
    jae .horizontal
    movdqu xmm1, [numbers + rcx*4]      ; 4 elements (any alignment)
    paddd xmm0, xmm1                    ; lane j collects elements j, j+4, j+8 ...
    add ecx, 4
    jmp .vector
.horizontal:
    ; {a, b, c, d} -> a+b+c+d
    pshufd xmm1, xmm0, 0x4E             ; {c, d, a, b}: swap the 64-bit halves
    paddd xmm0, xmm1                    ; {a+c, b+d, c+a, d+b}
    pshufd xmm1, xmm0, 0xB1             ; swap neighbours: {b+d, a+c, ...}
    paddd xmm0, xmm1                    ; every lane = a+b+c+d
    movd eax, xmm0                      ; lane 0 to eax
.tail:                                  ; the last COUNT % 4 elements
    cmp ecx, COUNT
    jae .done
    add eax, [numbers + rcx*4]
    inc ecx
    jmp .tail
.done:
    movsxd rbx, eax
    print "SSE2 sum:   %d\n", rbx
    sys_exit 0
