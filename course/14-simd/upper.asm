; upper.asm - lesson 14: change a whole buffer, 16 bytes per step + a tail
; Uppercase ASCII letters: where 'a' <= byte <= 'z', subtract 0x20.
; No branch per byte: a compare builds a mask, the mask selects the bytes.
%include "str.inc"
%include "fmt.inc"

section .data
text:  db "Hello, SIMD world! sixteen bytes per step, then a short tail.", 0
LEN    equ $ - text - 1                 ; 61 bytes: 3 full steps + 13
copy:  times LEN + 1 db 0

align 16
below_a: times 16 db 'a' - 1            ; 0x60
above_z: times 16 db 'z' + 1            ; 0x7B
case:    times 16 db 0x20               ; 'a' - 'A'

section .text
global _start

_start:
    mem_copy copy, text, LEN + 1        ; for the check at the end
    movdqa xmm5, [below_a]
    movdqa xmm6, [above_z]
    movdqa xmm7, [case]
    xor ecx, ecx
.vector:
    lea eax, [ecx + 16]
    cmp eax, LEN
    ja .tail                            ; fewer than 16 bytes left
    movdqu xmm0, [text + rcx]
    movdqa xmm1, xmm0
    pcmpgtb xmm1, xmm5                  ; byte > 'a'-1 ?  (signed compare:
    movdqa xmm2, xmm6                   ;  bytes >= 0x80 count as negative,
    pcmpgtb xmm2, xmm0                  ;  so they are never letters) 'z'+1 > byte ?
    pand xmm1, xmm2                     ; 0xFF exactly on the lowercase letters
    pand xmm1, xmm7                     ; 0x20 there, 0 elsewhere
    psubb xmm0, xmm1                    ; letters - 0x20, everything else - 0
    movdqu [text + rcx], xmm0
    add ecx, 16
    jmp .vector
.tail:                                  ; the last LEN % 16 bytes, one by one
    cmp ecx, LEN
    jae .done
    mov al, [text + rcx]
    cmp al, 'a'
    jb .keep
    cmp al, 'z'
    ja .keep
    sub al, 0x20
    mov [text + rcx], al
.keep:
    inc ecx
    jmp .tail
.done:
    print "%s\n", text
    str_upper copy                      ; the library's byte-at-a-time version
    str_eq copy, text
    .if rax == 1
        print "same as str_upper: yes\n"
    .else
        print "same as str_upper: NO\n"
    .endif
    sys_exit 0
