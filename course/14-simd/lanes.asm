; lanes.asm - lesson 14: one instruction, many numbers (packed vs scalar)
; An xmm register is 16 bytes. The instruction decides how to cut it into
; lanes: 4 dwords (paddd), 16 bytes (paddb), 4 floats (addps) ...
%include "fmt.inc"

section .data
align 16
ints_a:   dd 1, 2, 3, 4
ints_b:   dd 10, 20, 30, 40
bytes_a:  db 250, 251, 252, 253, 254, 255, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9
tens:     times 16 db 10
floats_a: dd 1.5, 2.5, 3.5, 4.5
floats_b: dd 0.25, 0.25, 0.25, 0.25

section .bss
alignb 16
out:      resb 16                       ; a register is stored here to print it

section .text
global _start

; show4d LABEL - print the 4 dwords at out (signed)
%macro show4d 1
    movsxd rax, dword [out]
    movsxd rbx, dword [out + 4]
    movsxd r12, dword [out + 8]
    movsxd r13, dword [out + 12]
    print "%-8s {%d, %d, %d, %d}\n", %1, rax, rbx, r12, r13
%endmacro

; show4f LABEL - print the 4 floats at out (each widened to a double)
%macro show4f 1
    cvtss2sd xmm0, [out]
    movq rax, xmm0
    cvtss2sd xmm0, [out + 4]
    movq rbx, xmm0
    cvtss2sd xmm0, [out + 8]
    movq r12, xmm0
    cvtss2sd xmm0, [out + 12]
    movq r13, xmm0
    print "%-8s {%.2f, %.2f, %.2f, %.2f}\n", %1, rax, rbx, r12, r13
%endmacro

_start:
    ; four 32-bit additions in one instruction
    movdqa xmm0, [ints_a]               ; aligned load: address % 16 == 0
    paddd xmm0, [ints_b]                ; {1+10, 2+20, 3+30, 4+40}
    movdqa [out], xmm0
    show4d "paddd"

    ; the same 16 bytes seen as 16 byte lanes: each wraps on its own
    movdqu xmm1, [bytes_a]              ; unaligned load works anywhere
    movdqa xmm2, xmm1
    paddb xmm1, [tens]                  ; 250+10 = 260 -> 4: no carry to the next lane
    paddusb xmm2, [tens]                ; unsigned saturation: stops at 255
    movdqa [out], xmm1
    print "paddb  "
    call show16
    movdqa [out], xmm2
    print "paddusb"
    call show16

    ; packed (ps) changes all four floats, scalar (ss) only lane 0
    movaps xmm3, [floats_a]
    movaps xmm4, xmm3
    addps xmm3, [floats_b]
    movaps [out], xmm3
    show4f "addps"
    addss xmm4, [floats_b]
    movaps [out], xmm4
    show4f "addss"
    movaps xmm5, [floats_a]
    mulps xmm5, xmm5                    ; each lane squared
    movaps [out], xmm5
    show4f "mulps"
    sys_exit 0

; show16 - print the 16 bytes at out as unsigned numbers
show16:
    xor ebx, ebx
.next:
    movzx eax, byte [out + rbx]
    print " %u", rax
    inc ebx
    cmp ebx, 16
    jb .next
    print "\n"
    ret
