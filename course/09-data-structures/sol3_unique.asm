; sol3_unique.asm - lesson 9, exercise 3: print each line once
; Lines are printed the first time they appear; a map remembers the lines
; already seen (the key is the line itself, given as pointer + length).

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "map.inc"

section .bss
rd:     resb NkReader_size
seen:   resb Map_size

section .text
global _start

_start:
    map_init seen
    reader_init rd, STDIN
    xor r12d, r12d                      ; lines read
    xor r13d, r13d                      ; duplicates dropped
    .while 1
        read_line rd
        .break rax == 0
        inc r12
        mov rbx, rax
        mov r14, rdx
        map_slotn seen, rbx, r14        ; rax = count slot, rdx = 1 if new
        inc qword [rax]
        .if rdx
            print "%S\n", rbx, r14
        .else
            inc r13
        .endif
    .endw
    eprint "%d lines, %d duplicates dropped\n", r12, r13
    sys_exit 0
