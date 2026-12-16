; sol1_wordfreq.asm - lesson 9, exercise 1: the most frequent words
; Reads text from stdin; words are runs of letters, compared without case.
; Prints the 5 most frequent (ties in alphabetical order).

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"
%include "map.inc"
%include "vec.inc"

%define TOP 5

struc Entry                     ; for sorting: a word and its count
  .name:  resq 1
  .count: resq 1
endstruc

section .bss
rd:     resb NkReader_size
counts: resb Map_size
list:   resb Vec_size
iter:   resq 1
wordbuf: resb 128                       ; (not "word": that is a NASM keyword)

section .text
global _start

; count_words(line, len) - every run of letters is a word
proc count_words, line, len
    uses rbx, r12, r13
    mov rbx, [line]
    mov r12, rbx
    add r12, [len]                      ; end
    .while rbx u< r12
        xor r13d, r13d                  ; letters in the current word
        .while rbx u< r12
            movzx eax, byte [rbx]
            or al, 0x20                 ; lower case (only matters for letters)
            .break al u< 'a' || al u> 'z'
            .if r13 u< 127
                mov [wordbuf + r13], al
                inc r13
            .endif
            inc rbx
        .endw
        .if r13 > 0
            map_slotn counts, wordbuf, r13 ; rax = address of the count
            inc qword [rax]
        .else
            inc rbx                     ; skip one non-letter
        .endif
    .endw
endproc

; before(a, b) -> rax = 1 if entry a sorts before entry b
proc before, a, b
    mov rax, [a]
    mov rcx, [b]
    mov rdx, [rax + Entry.count]
    .if rdx > [rcx + Entry.count]
        return 1
    .elseif rdx < [rcx + Entry.count]
        return 0
    .endif
    str_cmp qword [rax + Entry.name], qword [rcx + Entry.name]
    .if rax < 0
        return 1
    .endif
    return 0
endproc

_start:
    map_init counts
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        invoke count_words, rax, rdx
    .endw
    ; copy the map into a vec of entries
    vec_init list, Entry_size
    mov qword [iter], 0
    .while 1
        map_next counts, iter
        .break rax == 0
        mov r12, rax
        mov r13, rdx
        vec_add list
        mov [rax + Entry.name], r12
        mov [rax + Entry.count], r13
    .endw
    ; insertion sort, swapping whole 16-byte entries
    mov r12, [list + Vec.data]
    mov rbx, 1
    .while rbx u< [list + Vec.len]
        mov rcx, rbx
        .while rcx > 0
            mov r13, rcx
            shl r13, 4
            add r13, r12                ; entry rcx
            lea r14, [r13 - Entry_size] ; entry rcx - 1
            push rcx
            invoke before, r13, r14
            pop rcx
            .break rax == 0
            mov rax, [r13]              ; swap the two entries
            mov rdx, [r14]
            mov [r13], rdx
            mov [r14], rax
            mov rax, [r13 + 8]
            mov rdx, [r14 + 8]
            mov [r13 + 8], rdx
            mov [r14 + 8], rax
            dec rcx
        .endw
        inc rbx
    .endw
    print "%d different words\n", qword [list + Vec.len]
    xor ebx, ebx
    .while rbx u< [list + Vec.len] && rbx < TOP
        vec_at list, rbx
        print "%5d  %s\n", qword [rax + Entry.count], qword [rax + Entry.name]
        inc rbx
    .endw
    sys_exit 0
