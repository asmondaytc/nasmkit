; readline_fuzz.asm - every piece read_line returns from stdin, as
; "length newline-flag checksum"; tests/audit/readline_model.py predicts it
%include "fmt.inc"
%include "file.inc"
section .bss
rd: resb NkReader_size
section .text
global _start
_start:
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        mov r12, rcx                    ; newline flag
        mov r13, rdx                    ; length
        xor ebx, ebx                    ; checksum: sum of bytes
        xor ecx, ecx
        .while rcx u< r13
            movzx edx, byte [rax + rcx]
            add rbx, rdx
            inc rcx
        .endw
        print "%d %d %d\n", r13, r12, rbx
    .endw
    sys_exit 0
