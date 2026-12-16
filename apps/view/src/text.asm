; text.asm - the file as an array of lines, and searching it
%include "view.inc"

section .bss
lines:     resb Vec_size        ; Line items
text_data: resq 1

section .text

; text_load(path) -> rax = number of lines, or -errno
;   The file's newlines become NULs, so each line is a C string in place.
proc text_load, path
    uses rbx, r12, r13
    read_file qword [path]
    .if rax < 0
        return
    .endif
    mov [text_data], rax
    mov rbx, rax                        ; scan position
    lea r12, [rax + rdx]                ; end (read_file put a NUL there)
    vec_init lines, Line_size
    .if rbx == r12
        return 0                        ; empty file: no lines
    .endif
    .while 1
        mov r13, rbx                    ; line start
        .while rbx u< r12
            .break byte [rbx] == 10
            inc rbx
        .endw
        mov rax, rbx
        sub rax, r13                    ; length
        .if rax != 0
            .if byte [rbx - 1] == 13    ; Windows line end: drop the CR
                dec rax
            .endif
        .endif
        mov byte [r13 + rax], 0
        push rax
        push rax                        ; (keeps the stack 16-aligned)
        vec_add lines
        pop rcx
        pop rcx
        mov [rax + Line.ptr], r13
        mov [rax + Line.len], rcx
        .break rbx u>= r12
        inc rbx                         ; past the newline
        .break rbx u>= r12              ; a final newline ends the last line
    .endw
    mov rax, [lines + Vec.len]
endproc

; text_find(from, step, pat) -> rax = index of the first line at or after
;   `from` (step 1) or at or before it (step -1) that contains pat; -1 if none
proc text_find, from, step, pat
    uses rbx
    mov rbx, [from]
    .while 1
        .break rbx < 0
        .break rbx >= qword [lines + Vec.len]
        vec_at lines, rbx
        str_find qword [rax + Line.ptr], qword [pat]
        .if rax != 0
            return rbx
        .endif
        add rbx, [step]
    .endw
    return -1
endproc
