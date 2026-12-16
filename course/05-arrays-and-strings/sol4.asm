; sol4.asm - exercise 4: Caesar cipher, shift 3 (letters only)
%include "proc.inc"
%include "fmt.inc"

section .data
text: db "Attack at Dawn, xyz!", 0

section .text
global _start

_start:
    lea rsi, [text]
    .while byte [rsi] != 0
        movzx eax, byte [rsi]
        .if al u>= 'a' && al u<= 'z'
            sub al, 'a' - 3             ; 0..25, shifted
            .if al u>= 26
                sub al, 26              ; wrap around
            .endif
            add al, 'a'
        .elseif al u>= 'A' && al u<= 'Z'
            sub al, 'A' - 3
            .if al u>= 26
                sub al, 26
            .endif
            add al, 'A'
        .endif
        mov [rsi], al
        inc rsi
    .endw
    print "%s\n", text
    sys_exit 0
