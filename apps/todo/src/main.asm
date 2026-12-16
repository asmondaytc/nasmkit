; main.asm - todo: a to-do list for the terminal, written in assembly
;
;   todo [FILE]            full-screen list (default FILE: ~/.todo.txt)
;   todo -l [FILE]         print the list
;   todo -a TEXT [FILE]    add an item
;
; Built from three files: main.asm (this), list.asm (data, load/save) and
; ui.asm (screen); include/todo.inc is the shared interface.

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "todo.inc"
%include "debug.inc"

section .bss
pathbuf: resb 4096

section .text
global _start

; default_path() -> rax = "$HOME/.todo.txt" (or ".todo.txt" without HOME)
proc default_path
    env_get "HOME"
    .if rax == 0
        sprint pathbuf, 4096, ".todo.txt"
    .else
        sprint pathbuf, 4096, "%s/.todo.txt", rax
    .endif
    .if rax u>= 4096
        fail "todo: HOME is too long"
    .endif
    lea rax, [pathbuf]
endproc

; file_arg(i) -> rax = argument i, or the default path if it is missing
proc file_arg, i
    arg qword [i]
    .if rax == 0
        invoke default_path
    .endif
endproc

; print_list(path)
proc print_list, path
    uses rbx, r12
    xor ebx, ebx
    .while rbx u< [items + Vec.len]
        vec_at items, rbx
        mov r12, rax
        mov ecx, ' '
        .if qword [r12 + Item.done] != 0
            mov ecx, 'x'
        .endif
        lea rdx, [rbx + 1]
        print "%3d [%c] %s\n", rdx, rcx, qword [r12 + Item.text]
        inc rbx
    .endw
endproc

proc run
    uses rbx, r12
    arg 1
    mov rbx, rax                    ; first argument (or 0)
    .if rbx != 0
        str_eq rbx, "-l"
        .if rax
            invoke file_arg, 2
            mov r12, rax
            invoke list_load, r12
            or_die "todo: cannot read the list"
            invoke print_list, r12
            return 0
        .endif
        str_eq rbx, "-a"
        .if rax
            arg 2
            .if rax == 0
                fail "usage: todo -a TEXT [FILE]"
            .endif
            mov rbx, rax            ; text
            invoke file_arg, 3
            mov r12, rax
            invoke list_load, r12
            or_die "todo: cannot read the list"
            strlen rbx
            invoke list_add, rbx, rax
            invoke list_save, r12
            or_die "todo: cannot save the list"
            return 0
        .endif
        str_starts rbx, "-"
        .if rax
            fail "usage: todo [FILE] | todo -l [FILE] | todo -a TEXT [FILE]"
        .endif
        mov r12, rbx                ; todo FILE
    .else
        invoke default_path
        mov r12, rax
    .endif
    invoke list_load, r12
    or_die "todo: cannot read the list"
    invoke ui_run, r12
endproc

_start:
    args_init
    crash_report                ; (restores the terminal first)
    invoke run
    quit rax
