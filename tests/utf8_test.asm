; utf8_test.asm - char_width of every code point, and utf8_decode of the
; bytes given on stdin: tests/run.sh compares both with Python
;   utf8_test widths   writes one byte (the width) per code point 0..10FFFF
;   utf8_test decode   reads bytes from stdin, writes "cp len" per character
%include "fmt.inc"
%include "str.inc"
%include "args.inc"
%include "file.inc"
section .bss
out:  resb 0x110000
section .text
global _start
_start:
    args_init
    arg 1
    str_eq rax, "widths"
    .if rax != 0
        xor ebx, ebx
        .while rbx <= 0x10FFFF
            char_width rbx
            mov [out + rbx], al
            inc rbx
        .endw
        sys_write STDOUT, out, 0x110000
        sys_exit 0
    .endif
    read_file "/dev/stdin"
    or_die "stdin"
    mov rbx, rax                        ; position
    lea r12, [rax + rdx]                ; end
    .while rbx u< r12
        utf8_decode rbx
        mov r13, rax
        mov r14, rdx
        print "%x %d\n", r13, r14
        add rbx, r14
    .endw
    sys_exit 0
