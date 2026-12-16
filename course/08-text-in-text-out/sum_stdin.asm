; sum_stdin.asm - lesson 8: read lines, split them into words, parse numbers
; Adds up every number on standard input; anything else is reported.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size
line:   resb 256
cursor: resq 1

section .text
global _start

_start:
    reader_init rd, STDIN
    xor r12d, r12d              ; sum
    xor r13d, r13d              ; line number
    .while 1
        read_line rd            ; rax = line (not NUL-terminated), rdx = length
        .break rax == 0
        inc r13
        ; copy it so it ends with a 0 byte: next_token needs that
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        lea rax, [line]
        mov [cursor], rax
        .while 1
            next_token cursor, " \t"    ; rax = word, rdx = its length
            .break rax == 0
            mov r14, rax
            mov r15, rdx
            parse_sdec r14              ; rax = value, rdx = first unused byte
            lea rcx, [r14 + r15]
            .if rdx == rcx              ; the whole word was a number
                add r12, rax
            .else
                print "line %d: '%S' is not a number\n", r13, r14, r15
            .endif
        .endw
    .endw
    print "sum = %d\n", r12
    sys_exit 0
