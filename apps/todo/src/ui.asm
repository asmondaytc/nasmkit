; ui.asm - the full-screen interface of the todo app
;
;   up/down (or k/j)  move        space/Enter  done / not done
;   a                 add         d/Delete     delete
;   K / J             move the item up / down  Home/End/PgUp/PgDn
;   q or Esc          save and quit
; Every change is saved at once, so nothing is lost if the terminal closes.

%include "proc.inc"
%include "fmt.inc"
%include "term_ansi.inc"
%include "str.inc"
%include "todo.inc"

extern nk_errno_str

section .bss
path:     resq 1                ; file name
sel:      resq 1                ; selected item
top:      resq 1                ; first item shown
rows:     resq 1                ; terminal size
cols:     resq 1
msg:      resb 128              ; status line ("" = none)
linebuf:  resb 1024
inputbuf: resb 512

section .text

; save() - write the list; on failure put the reason in the status line
proc save
    invoke list_save, qword [path]
    .if rax < 0                     ; -errno
        neg rax
        mov rdi, rax
        call nk_errno_str           ; rax = the error's text
        sprint msg, 128, "save failed: %s", rax
    .endif
endproc

; draw() - repaint the whole screen
proc draw
    uses rbx, r12, r13, r14
    local area, done
    term_size
    mov [rows], rax
    mov [cols], rdx
    sub rax, 4                      ; title, rule, rule, help
    .if rax < 1
        mov rax, 1
    .endif
    mov [area], rax
    ; keep the selection on screen
    mov rax, [sel]
    .if rax < [top]
        mov [top], rax
    .endif
    mov rcx, [top]
    add rcx, [area]
    .if rax >= rcx
        sub rax, [area]
        inc rax
        mov [top], rax
    .endif

    term_home
    invoke list_count_done
    mov [done], rax
    term_bold
    print " nasmkit todo"
    term_reset
    print "  %s  (%d items, %d done)", qword [path], qword [items + Vec.len], qword [done]
    term_clear_eol
    term_goto 2, 1
    invoke rule
    ; the items
    xor ebx, ebx                    ; screen line within the area
    .while rbx < [area]
        lea rax, [rbx + 3]
        term_goto rax, 1
        mov r12, [top]
        add r12, rbx                ; item index
        .if r12 u< [items + Vec.len]
            vec_at items, r12
            mov r13, rax
            mov r14d, ' '
            .if qword [r13 + Item.done] != 0
                mov r14d, 'x'
            .endif
            .if r12 == [sel]
                term_reverse
            .endif
            .if qword [r13 + Item.done] != 0
                term_dim
            .endif
            sprint linebuf, 1024, " [%c] %s ", r14, qword [r13 + Item.text]
            mov rcx, [cols]         ; cut to the screen width
            .if rax u> rcx
                mov rax, rcx
            .endif
            sys_write STDOUT, linebuf, rax
            term_reset
        .endif
        term_clear_eol
        inc rbx
    .endw
    ; bottom: rule (or a message) and the help line
    mov rax, [rows]
    dec rax
    term_goto rax, 1
    .if byte [msg] != 0
        term_bold
        print " %s", msg
        term_reset
        term_clear_eol
        mov byte [msg], 0
    .else
        invoke rule
    .endif
    term_goto qword [rows], 1
    term_dim
    print " up/down move  space done  a add  d delete  K/J move item  q quit"
    term_reset
    term_clear_eol
endproc

; rule() - a line of dashes across the screen
proc rule
    uses rbx
    mov rbx, [cols]
    .if rbx u> 1023
        mov rbx, 1023
    .endif
    mem_set linebuf, '-', rbx
    sys_write STDOUT, linebuf, rbx
endproc

; prompt_add() - read a new item on the bottom line and add it
proc prompt_add
    uses rbx
    term_goto qword [rows], 1
    term_clear_line
    term_show_cursor
    print " New item: "
    term_read_line inputbuf, 512
    mov rbx, rax
    term_hide_cursor
    .if rbx > 0                     ; -1 = cancelled, 0 = empty
        invoke list_add, inputbuf, rbx
        mov rax, [items + Vec.len]
        dec rax
        mov [sel], rax              ; select the new item
        invoke save
    .endif
endproc

; ui_run(path) - the interactive loop
proc ui_run, file
    uses rbx
    mov rax, [file]
    mov [path], rax
    mov qword [sel], 0
    mov qword [top], 0
    mov byte [msg], 0
    term_raw
    jerr .not_a_terminal
    term_alt_screen
    term_hide_cursor
    term_clear
    .while 1
        invoke draw
        read_keycode
        mov rbx, rax
        mov rcx, [items + Vec.len]
        .if rbx == 'q' || rbx == TK_ESC || rbx == -1
            .break
        .elseif rbx == TK_UP || rbx == 'k'
            .if qword [sel] u> 0
                dec qword [sel]
            .endif
        .elseif rbx == TK_DOWN || rbx == 'j'
            mov rax, [sel]
            inc rax
            .if rax u< rcx
                mov [sel], rax
            .endif
        .elseif rbx == TK_HOME
            mov qword [sel], 0
        .elseif rbx == TK_END
            .if rcx u> 0
                dec rcx
                mov [sel], rcx
            .endif
        .elseif rbx == TK_PGUP
            mov rax, [sel]
            sub rax, 10
            .if rax < 0
                xor eax, eax
            .endif
            mov [sel], rax
        .elseif rbx == TK_PGDN
            mov rax, [sel]
            add rax, 10
            .if rax u>= rcx
                mov rax, rcx
                dec rax
            .endif
            .if rax < 0
                xor eax, eax
            .endif
            mov [sel], rax
        .elseif rbx == ' ' || rbx == 10 || rbx == 13
            invoke list_toggle, qword [sel]
            invoke save
        .elseif rbx == 'a'
            invoke prompt_add
        .elseif rbx == 'd' || rbx == TK_DELETE
            .if rcx u> 0
                invoke list_delete, qword [sel]
                mov rax, [sel]
                .if rax u>= [items + Vec.len] && rax u> 0
                    dec qword [sel]
                .endif
                invoke save
            .endif
        .elseif rbx == 'K'
            mov rax, [sel]
            .if rax u> 0
                lea rdx, [rax - 1]
                invoke list_swap, rax, rdx
                dec qword [sel]
                invoke save
            .endif
        .elseif rbx == 'J'
            mov rax, [sel]
            lea rdx, [rax + 1]
            .if rdx u< rcx
                invoke list_swap, rax, rdx
                inc qword [sel]
                invoke save
            .endif
        .endif
    .endw
    term_cleanup                    ; mode, colours, cursor, main screen
    return 0
.not_a_terminal:
    eprint "todo: stdin is not a terminal (use -l to list, -a to add)\n"
    return 1
endproc
