; find.asm - lesson 14: compare 16 bytes at once, turn the result into bits
; pcmpeqb writes 0xFF into every byte lane that matches, 0x00 elsewhere;
; pmovmskb collects the top bit of each lane into an ordinary register.
%include "fmt.inc"

section .data
text: db "hello, world! ok"             ; exactly 16 bytes, no NUL needed

section .bss
alignb 16
out:  resb 16

section .text
global _start

_start:
    ; 1. broadcast 'o' to all 16 lanes
    mov eax, 'o'
    imul eax, eax, 0x01010101           ; 'o' in each of the 4 bytes of eax
    movd xmm1, eax                      ; into lane 0 (a dword)
    pshufd xmm1, xmm1, 0                ; dword 0 copied to all 4 dwords

    ; 2. compare: a mask of 0xFF / 0x00 bytes
    movdqu xmm0, [text]
    pcmpeqb xmm0, xmm1
    movdqa [out], xmm0
    pmovmskb r12d, xmm0                 ; (see 3.; now, before print changes xmm0)
    print "mask bytes:"
    xor ebx, ebx
.byte:
    movzx eax, byte [out + rbx]
    print " %02x", rax
    inc ebx
    cmp ebx, 16
    jb .byte
    print "\n"

    ; 3. one bit per lane: bit i = byte i matched (pmovmskb, above)
    mov ebx, r12d
    print "pmovmskb:   %016b (bit 0 is on the right)\n", rbx

    ; 4. walk the set bits: bsf finds the lowest, and x & (x-1) clears it
    print "'o' at:"
.next:
    test ebx, ebx
    jz .done
    bsf eax, ebx                        ; index of the lowest set bit
    print " %d", rax
    lea eax, [rbx - 1]
    and ebx, eax                        ; clear that bit
    jmp .next
.done:
    print "\n"
    sys_exit 0
