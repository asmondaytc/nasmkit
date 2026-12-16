; sol1_bars.asm - lesson 10, exercise 1: a coloured bar chart
; Each input line is "LABEL VALUE" (0..100); the bar is green below 40,
; yellow below 75, red from 75.

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size
line:   resb 128
cursor: resq 1
bar:    resb 64

section .text
global _start

_start:
    reader_init rd, STDIN
    mem_set bar, '#', 50
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 127
            mov rdx, 127
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        lea rax, [line]
        mov [cursor], rax
        next_token cursor, " "
        .continue rax == 0
        mov r12, rax                    ; label
        mov r13, rdx
        next_token cursor, " "
        .continue rax == 0
        parse_udec rax
        .if rax u> 100
            mov rax, 100
        .endif
        mov r14, rax                    ; value
        print "%-8S %3d ", r12, r13, r14
        .if r14 u< 40
            term_fg GREEN
        .elseif r14 u< 75
            term_fg YELLOW
        .else
            term_fg RED
        .endif
        mov rax, r14
        shr rax, 1                      ; 2 per character: at most 50
        sys_write STDOUT, bar, rax
        term_reset
        print_lit 10
    .endw
    sys_exit 0
