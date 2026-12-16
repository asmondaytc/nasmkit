; list.asm - the to-do list: items in a vec, loaded from / saved to a file
;
; File format, one item per line:   [ ] something to do
;                                    [x] something done
; Other lines are read as not-done items.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "heap.inc"
%include "str.inc"
%include "todo.inc"

section .bss
items:      resb Vec_size

section .text

; list_add(text, len) -> rax = the new Item (not done, with a copy of text)
proc list_add, text, len
    uses rbx
    mov rax, [len]
    inc rax
    mem_alloc rax
    .if rax == 0
        fail "todo: out of memory"
    .endif
    mov rbx, rax
    mem_copy rbx, qword [text], qword [len]
    mov rax, [len]
    mov byte [rbx + rax], 0
    vec_add items                   ; rax = new zeroed Item
    mov [rax + Item.text], rbx
endproc

; list_load(path) -> rax = 0, or -errno (a missing file is not an error)
proc list_load, path
    uses rbx, r12, r13
    local data, cursor
    vec_init items, Item_size
    read_file qword [path]
    .if rax == -ENOENT
        return 0                    ; no file yet: empty list
    .endif
    jerr .ret                       ; any other error: report it
    mov [data], rax
    mov [cursor], rax
    .while 1
        lea rax, [cursor]
        next_line rax
        .break rax == 0
        mov rbx, rax                ; line start
        mov r12, rdx                ; line length
        .continue r12 == 0          ; skip empty lines
        xor r13d, r13d              ; done?
        .if r12 u>= 4 && byte [rbx] == '[' && byte [rbx + 2] == ']' && byte [rbx + 3] == ' '
            .if byte [rbx + 1] == 'x'
                mov r13d, 1
            .endif
            add rbx, 4              ; the text starts after "[x] "
            sub r12, 4
        .endif
        invoke list_add, rbx, r12
        mov [rax + Item.done], r13
    .endw
    free_file qword [data]
    xor eax, eax
.ret:
endproc

; list_save(path) -> rax = 0 or -errno. Writes path.tmp, then renames it
; over path, so a crash never leaves a half-written list.
proc list_save, path
    uses rbx, r12, r13
    local fd, tmp:4096
    lea rax, [tmp]
    sprint rax, 4096, "%s.tmp", qword [path]
    lea rax, [tmp]
    sys_open rax, O_WRONLY | O_CREAT | O_TRUNC, 0644o
    jerr .ret
    mov [fd], rax
    xor ebx, ebx
    .while rbx u< [items + Vec.len]
        vec_at items, rbx
        mov r12, rax
        mov r13d, ' '
        .if qword [r12 + Item.done] != 0
            mov r13d, 'x'
        .endif
        fprint qword [fd], "[%c] %s\n", r13, qword [r12 + Item.text]
        inc rbx
    .endw
    sys_close qword [fd]
    lea rax, [tmp]
    sys_rename rax, qword [path]
.ret:
endproc

proc list_delete, index
    uses rbx
    vec_at items, qword [index]
    .if rax != 0
        mem_free qword [rax + Item.text]
        vec_remove items, qword [index]
    .endif
endproc

proc list_toggle, index
    vec_at items, qword [index]
    .if rax != 0
        xor qword [rax + Item.done], 1
    .endif
endproc

; list_swap(a, b) - exchange two items (both must exist)
proc list_swap, a, b
    uses rbx, r12
    vec_at items, qword [a]
    mov rbx, rax
    vec_at items, qword [b]
    .if rbx != 0 && rax != 0
        mov rcx, [rbx + Item.text]
        mov rdx, [rax + Item.text]
        mov [rbx + Item.text], rdx
        mov [rax + Item.text], rcx
        mov rcx, [rbx + Item.done]
        mov rdx, [rax + Item.done]
        mov [rbx + Item.done], rdx
        mov [rax + Item.done], rcx
    .endif
endproc

proc list_count_done
    uses rbx, r12
    xor ebx, ebx
    xor r12d, r12d
    .while rbx u< [items + Vec.len]
        vec_at items, rbx
        add r12, [rax + Item.done]
        inc rbx
    .endw
    return r12
endproc
