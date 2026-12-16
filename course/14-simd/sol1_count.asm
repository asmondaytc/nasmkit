; sol1_count.asm - lesson 14, exercise 1: count one byte value in a buffer
; Here: how many lines (newline bytes) a text has, 16 bytes per step,
; checked against a plain loop.
%include "fmt.inc"

section .data
text:
    db "Tyger Tyger, burning bright,", 10
    db "In the forests of the night;", 10
    db "What immortal hand or eye,", 10
    db "Could frame thy fearful symmetry?", 10
    db 10
    db "In what distant deeps or skies.", 10
    db "Burnt the fire of thine eyes?", 10
    db "On what wings dare he aspire?", 10
    db "What the hand, dare seize the fire?", 10
LEN equ $ - text                        ; 248 bytes

section .text
global _start

; count16(rdi = buffer, rsi = length, edx = byte) -> rax = count
count16:
    imul edx, edx, 0x01010101           ; (edx holds just the byte: 0-255)
    movd xmm1, edx
    pshufd xmm1, xmm1, 0                ; the byte in all 16 lanes
    xor eax, eax
    xor ecx, ecx
.vector:
    lea r8, [rcx + 16]
    cmp r8, rsi
    ja .tail                            ; fewer than 16 left
    movdqu xmm0, [rdi + rcx]
    pcmpeqb xmm0, xmm1
    pmovmskb r9d, xmm0                  ; bit i = byte i matched
.bits:                                  ; add the number of set bits
    test r9d, r9d                       ; (popcnt r9d, r9d does this in one
    jz .next                            ;  instruction: check CPU_POPCNT)
    inc rax
    lea r10d, [r9 - 1]
    and r9d, r10d                       ; clear the lowest set bit
    jmp .bits
.next:
    add rcx, 16
    jmp .vector
.tail:
    movd r9d, xmm1                      ; the byte again (low 8 bits)
.tail_loop:
    cmp rcx, rsi
    jae .done
    cmp [rdi + rcx], r9b
    jne .skip
    inc rax
.skip:
    inc rcx
    jmp .tail_loop
.done:
    ret

_start:
    lea rdi, [text]
    mov esi, LEN
    mov edx, 10
    call count16
    mov rbx, rax
    xor r12d, r12d                      ; the plain loop, for comparison
    xor ecx, ecx
.plain:
    cmp byte [text + rcx], 10
    jne .no
    inc r12
.no:
    inc ecx
    cmp ecx, LEN
    jb .plain
    print "%d bytes, %d lines (plain loop: %d)\n", LEN, rbx, r12

    lea rdi, [text]                     ; and another byte
    mov esi, LEN
    mov edx, 'e'
    call count16
    print "letter e: %d times\n", rax
    sys_exit 0
