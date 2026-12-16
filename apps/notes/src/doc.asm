; doc.asm - the document: loading and saving the text buffer

%include "proc.inc"
%include "gtk.inc"
%include "file.inc"
%include "str.inc"
%include "notes.inc"

section .bss
buffer: resq 1
path:   resb 4096
alignb 16
iter_start: resb GTK_TEXT_ITER_SIZE
iter_end:   resb GTK_TEXT_ITER_SIZE

section .text

; doc_load(filename) -> rax = 0 or -errno; on success the buffer holds the
; file, path is set and the buffer counts as unmodified
proc doc_load, filename
    uses rbx, r12
    read_file qword [filename]
    jerr .ret
    mov rbx, rax                    ; text (NUL-terminated)
    mov r12, rdx                    ; length
    invoke gtk_text_buffer_set_text, qword [buffer], rbx, r12
    free_file rbx
    str_copy path, qword [filename], 4096
    invoke gtk_text_buffer_set_modified, qword [buffer], FALSE
    invoke update_title
    xor eax, eax
.ret:
endproc

; doc_save(filename) -> rax = 0 or -errno
proc doc_save, filename
    uses rbx, r12
    invoke gtk_text_buffer_get_bounds, qword [buffer], iter_start, iter_end
    invoke gtk_text_buffer_get_text, qword [buffer], iter_start, iter_end, FALSE
    mov rbx, rax                    ; UTF-8 text, owned by us (g_free)
    strlen rbx
    write_file qword [filename], rbx, rax
    mov r12, rax                    ; 0 or -errno
    invoke g_free, rbx
    .if r12 == 0
        str_copy path, qword [filename], 4096
        invoke gtk_text_buffer_set_modified, qword [buffer], FALSE
        invoke update_title
    .endif
    return r12
endproc

proc doc_clear
    invoke gtk_text_buffer_set_text, qword [buffer], "", 0
    mov byte [path], 0
    invoke gtk_text_buffer_set_modified, qword [buffer], FALSE
    invoke update_title
endproc

proc doc_modified
    invoke gtk_text_buffer_get_modified, qword [buffer]
    .if eax != 0
        return 1
    .endif
    return 0
endproc
