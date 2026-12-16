; ui.asm - dupes -i: a full-screen chooser
;
; One group at a time: the files with their marks (keep, DELETE, LINK).
; Nothing is marked at the start; at least one copy per group always stays
; "keep". q (or Enter) goes on to the plan and the question; Esc cancels.
; The screen is drawn into a buffer and written at once (no flicker).
%include "dupes.inc"

%define OBSIZE 131072

section .bss
ob:        resb OBSIZE                  ; what goes to the screen
obpos:     resq 1
cur_group: resq 1
cursor:    resq 1                       ; item index (a file, not a hard-link name)
offset:    resq 1                       ; first item shown
rows:      resq 1
cols:      resq 1
status:    resq 1                       ; message for the status line, or 0
line:      resb 1024
size1:     resb 32
size2:     resb 32
devnull:   resq 1
argv_open: resq 3                       ; "xdg-open", path, 0

section .rodata
cstr s_open, "xdg-open"
cstr m_lastkeep, "At least one copy of each group is kept: mark another copy keep first."
cstr m_opened, "Opening the file with xdg-open ..."
cstr m_noopen, "Could not run xdg-open."
cstr m_rule, "Marked by the rule: one copy kept, the others to delete."
cstr m_ruleall, "Marked every group by the rule: one copy kept, the others to delete."
cstr help, "↑↓ file  ←→ group  Space/u/d/l mark  a/A rule  o open  q done  Esc cancel"

section .text

; ---- the output buffer -----------------------------------------------------------

; put(str) - append a NUL-terminated string
proc put, s
    uses rbx
    strlen qword [s]
    mov rbx, rax
    mov rax, [obpos]
    add rax, rbx
    .if rax u> OBSIZE
        return
    .endif
    mov rax, [obpos]
    lea rdi, [ob + rax]
    mem_copy rdi, qword [s], rbx
    add [obpos], rbx
endproc

; putf: put the result of a format
%macro putf 1-8
    sprint line, 1024, %{1:-1}
    invoke put, line
%endmacro

; put_fit(str, columns) - append at most COLUMNS screen columns of str
proc put_fit, s, ncols
    uses rbx, r12, r13
    mov rbx, [s]
    xor r12d, r12d                      ; columns used
    .while byte [rbx] != 0
        utf8_decode rbx
        mov r13, rdx                    ; its bytes
        .if rax u< 32
            mov eax, '?'
        .endif
        char_width rax
        add rax, r12
        .break rax u> qword [ncols]
        mov r12, rax
        mov rax, [obpos]
        add rax, r13
        .break rax u> OBSIZE
        mov rax, [obpos]
        lea rdi, [ob + rax]
        mem_copy rdi, rbx, r13
        add [obpos], r13
        add rbx, r13
    .endw
endproc

; put_path(path, columns) - the path, or its start, "…" and its end: the
;   start says which folder, the end which file
proc put_path, p, ncols
    uses rbx, r12, r13
    str_width qword [p]
    .if rax u<= qword [ncols]
        invoke put_fit, qword [p], qword [ncols]
        return
    .endif
    mov r12, rax                        ; columns of the whole path
    mov r13, [ncols]
    dec r13                             ; room besides the "…"
    mov rax, r13
    xor edx, edx
    mov rcx, 3
    div rcx                             ; a third for the start
    push rax
    push rax
    invoke put_fit, qword [p], rax
    invoke put, ellipsis
    pop rax
    pop rax
    sub r13, rax                        ; the rest for the end
    ; skip characters from the front until what is left fits
    mov rbx, [p]
    .while r12 u> r13
        utf8_decode rbx
        add rbx, rdx
        char_width rax
        sub r12, rax
    .endw
    invoke put_fit, rbx, r13
endproc

section .rodata
ellipsis: db 0xE2, 0x80, 0xA6, 0        ; "…"
section .text

proc flush
    sys_write STDOUT, ob, qword [obpos]
    mov qword [obpos], 0
endproc

; ---- helpers -----------------------------------------------------------------

; item(i) -> rax = address of item i of the current group
proc item, i
    vec_at groups, qword [cur_group]
    mov rcx, [rax + Group.first]
    add rcx, [i]
    imul rcx, File_size
    mov rax, [files + Vec.data]
    add rax, rcx
endproc

; kept_count(group) -> rax = files of the group marked keep
proc kept_count, g
    uses rbx, r12
    mov r12, [g]
    xor ebx, ebx
    xor ecx, ecx
    .while rbx < qword [r12 + Group.total]
        mov rax, [r12 + Group.first]
        add rax, rbx
        imul rax, File_size
        add rax, [files + Vec.data]
        .if qword [rax + File.state] != FS_LINK
            .if qword [rax + File.action] == ACT_KEEP
                inc rcx
            .endif
        .endif
        inc rbx
    .endw
    mov rax, rcx
endproc

; set_action(action) - mark the file under the cursor
proc set_action, act
    uses rbx, r12
    invoke item, qword [cursor]
    mov rbx, rax
    mov rax, [act]
    .if rax == qword [rbx + File.action]
        return
    .endif
    .if qword [rbx + File.action] == ACT_KEEP
        vec_at groups, qword [cur_group]
        invoke kept_count, rax
        .if rax <= 1
            mov qword [status], m_lastkeep
            return
        .endif
    .endif
    mov rax, [act]
    mov [rbx + File.action], rax
    ; its other names (hard links) follow it
    mov r12, [cursor]
    .while 1
        inc r12
        vec_at groups, qword [cur_group]
        .break r12 >= qword [rax + Group.total]
        invoke item, r12
        .break qword [rax + File.state] != FS_LINK
        mov rcx, [act]
        mov [rax + File.action], rcx
    .endw
endproc

; move_cursor(step) - to the next file (+1) or the previous one (-1)
proc move_cursor, step
    uses rbx
    mov rbx, [cursor]
    .while 1
        add rbx, [step]
        .break rbx < 0
        vec_at groups, qword [cur_group]
        .break rbx >= qword [rax + Group.total]
        invoke item, rbx
        .if qword [rax + File.state] != FS_LINK
            mov [cursor], rbx
            .break
        .endif
    .endw
endproc

; go_group(index) - show another group
proc go_group, i
    mov rax, [i]
    .if rax < 0
        xor eax, eax
    .endif
    mov rcx, [groups + Vec.len]
    dec rcx
    .if rax > rcx
        mov rax, rcx
    .endif
    mov [cur_group], rax
    mov qword [cursor], 0
    mov qword [offset], 0
endproc

; open_file() - the file under the cursor in its usual program (xdg-open)
proc open_file
    invoke item, qword [cursor]
    mov rax, [rax + File.path]
    lea rcx, [s_open]
    mov [argv_open], rcx
    mov [argv_open + 8], rax
    mov qword [argv_open + 16], 0
    spawn_io argv_open, qword [devnull], qword [devnull], qword [devnull]
    .if rax < 0
        mov qword [status], m_noopen
    .else
        mov qword [status], m_opened
    .endif
endproc

; ---- drawing -----------------------------------------------------------------

proc draw
    uses rbx, r12, r13, r14, r15
    local listrows, ndel, nlnk, freed
    term_size
    .if rax < 8
        mov rax, 8
    .endif
    .if rdx < 20                        ; (narrower: lines would wrap)
        mov rdx, 20
    .endif
    mov [rows], rax
    mov [cols], rdx
    sub rax, 5
    mov [listrows], rax
    invoke put, `\e[H`
    ; the header
    vec_at groups, qword [cur_group]
    mov r12, rax
    invoke human2, qword [r12 + Group.size], size1
    mov rax, [cur_group]
    inc rax
    sprint line, 1024, " dupes   group %d of %d   %d identical files, %s each", rax, qword [groups + Vec.len], qword [r12 + Group.count], size1
    invoke put, `\e[1;30;42m`
    invoke put_fit, line, qword [cols]
    invoke put, `\e[K\e[0m\r\n\e[K\r\n`
    ; keep the cursor on the screen
    mov rax, [cursor]
    .if rax < qword [offset]
        mov [offset], rax
    .endif
    mov rcx, [offset]
    add rcx, [listrows]
    .if rax >= rcx
        sub rax, [listrows]
        inc rax
        mov [offset], rax
    .endif
    ; the files
    xor r13d, r13d                      ; screen line
    mov rbx, [offset]
    .while r13 < qword [listrows]
        .if rbx < qword [r12 + Group.total]
            invoke item, rbx
            mov r14, rax
            .if qword [r14 + File.state] == FS_LINK
                invoke put, `           \e[2malso named `
                mov rax, [cols]
                sub rax, 22
                invoke put_path, qword [r14 + File.path], rax
                invoke put, `\e[0m`
            .else
                .if rbx == qword [cursor]
                    invoke put, `\e[1m> `
                .else
                    invoke put, `  `
                .endif
                mov rax, [r14 + File.action]
                .if rax == ACT_KEEP
                    invoke put, `\e[32mkeep   \e[0m `
                .elseif rax == ACT_DELETE
                    invoke put, `\e[1;31mDELETE \e[0m `
                .else
                    invoke put, `\e[1;33mLINK   \e[0m `
                .endif
                .if rbx == qword [cursor]
                    invoke put, `\e[1m`
                .endif
                mov rax, [cols]
                sub rax, 11
                invoke put_path, qword [r14 + File.path], rax
                invoke put, `\e[0m`
            .endif
        .endif
        invoke put, `\e[K\r\n`
        inc r13
        inc rbx
    .endw
    ; the status line
    .if qword [status] != 0
        invoke put, `\e[33m`
        invoke put_fit, qword [status], qword [cols]
        invoke put, `\e[0m`
    .endif
    invoke put, `\e[K\r\n`
    ; the totals over all groups
    mov qword [ndel], 0
    mov qword [nlnk], 0
    mov qword [freed], 0
    mov r14, [files + Vec.data]
    xor ebx, ebx
    .while rbx < qword [files + Vec.len]
        .if qword [r14 + File.group] != 0
            .if qword [r14 + File.state] != FS_LINK
                mov rax, [r14 + File.action]
                .if rax == ACT_DELETE
                    inc qword [ndel]
                .elseif rax == ACT_LINK
                    inc qword [nlnk]
                .endif
                .if rax != ACT_KEEP
                    mov rax, [r14 + File.size]
                    add [freed], rax
                .endif
            .endif
        .endif
        add r14, File_size
        inc rbx
    .endw
    invoke human2, qword [freed], size2
    sprint line, 1024, "Marked: %d to delete, %d to link, about %s freed", qword [ndel], qword [nlnk], size2
    invoke put_fit, line, qword [cols]
    invoke put, `\e[K\r\n\e[2m`
    invoke put_fit, help, qword [cols]
    invoke put, `\e[K\e[0m\e[J`
    invoke flush
endproc

; ---- the loop ------------------------------------------------------------------

; choose_ui() -> rax = 1 to go on to the plan, 0 to change nothing
proc choose_ui
    uses rbx
    term_raw
    .if rax < 0
        eprint "dupes: -i needs a terminal\n"
        return 0
    .endif
    sys_open "/dev/null", O_RDWR, 0
    mov [devnull], rax
    term_alt_screen
    term_hide_cursor
    invoke go_group, 0
    mov rbx, -1
    .while 1
        wait_any 0                      ; collect finished xdg-open runs
        invoke draw
        mov qword [status], 0
        read_keycode
        .if rax == -1
            mov rbx, 0
            .break
        .elseif rax == TK_ESC
            mov rbx, 0
            .break
        .elseif rax == 'q'
            mov rbx, 1
            .break
        .elseif rax == 13
            mov rbx, 1
            .break
        .elseif rax == 10
            mov rbx, 1
            .break
        .elseif rax == TK_UP
            invoke move_cursor, -1
        .elseif rax == 'k'
            invoke move_cursor, -1
        .elseif rax == TK_DOWN
            invoke move_cursor, 1
        .elseif rax == 'j'
            invoke move_cursor, 1
        .elseif rax == TK_RIGHT
            mov rax, [cur_group]
            inc rax
            invoke go_group, rax
        .elseif rax == 'n'
            mov rax, [cur_group]
            inc rax
            invoke go_group, rax
        .elseif rax == TK_PGDN
            mov rax, [cur_group]
            inc rax
            invoke go_group, rax
        .elseif rax == TK_LEFT
            mov rax, [cur_group]
            dec rax
            invoke go_group, rax
        .elseif rax == 'p'
            mov rax, [cur_group]
            dec rax
            invoke go_group, rax
        .elseif rax == TK_PGUP
            mov rax, [cur_group]
            dec rax
            invoke go_group, rax
        .elseif rax == 'g'
            invoke go_group, 0
        .elseif rax == 'G'
            invoke go_group, qword [groups + Vec.len]
        .elseif rax == ' '
            invoke item, qword [cursor]
            mov rax, [rax + File.action]
            inc rax
            .if rax > ACT_LINK
                xor eax, eax
            .endif
            invoke set_action, rax
        .elseif rax == 'u'
            invoke set_action, ACT_KEEP
        .elseif rax == 'd'
            invoke set_action, ACT_DELETE
        .elseif rax == 'l'
            invoke set_action, ACT_LINK
        .elseif rax == 'a'
            vec_at groups, qword [cur_group]
            invoke act_rule_group, rax, ACT_DELETE
            mov qword [status], m_rule
        .elseif rax == 'A'
            invoke act_choose, ACT_DELETE
            mov qword [status], m_ruleall
        .elseif rax == 'o'
            invoke open_file
        .endif
    .endw
    term_cleanup
    mov rax, rbx
endproc
