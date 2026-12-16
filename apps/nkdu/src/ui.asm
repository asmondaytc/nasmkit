; ui.asm - the browser: one directory at a time, biggest first
;
;   Row 0: the directory's path; row 1: its total; then one row per
;   entry (mark, size, graph, name); the last row: the keys, a message or
;   a question. Works down to about 40x10 and follows the window's size.
%include "nkdu.inc"
%include "ncurses.inc"

%define PAIR_HEAD 1
%define PAIR_ASK  2

%define GRAPH_BAR      0
%define GRAPH_PERCENT  1
%define GRAPH_BOTH     2

section .bss
cur:      resq 1                        ; the directory shown
sel:      resq 1                        ; index of the selected entry
offset:   resq 1                        ; first entry shown
order:    resq 1                        ; SORT_SIZE / SORT_NAME
graph:    resq 1                        ; GRAPH_*
nrows:    resq 1                        ; screen size
ncols:    resq 1
listrows: resq 1                        ; rows for entries
message:  resq 1                        ; text for the last row, or 0
msgbuf:   resb 1024
totbuf:   resb 256
pathbuf:  resb PATH_MAX
sizebuf:  resb 32
sizebuf2: resb 32

section .rodata
cstr help_text, " ↑↓ move  →/Enter open  ← up  s sort  g graph  d delete  q quit"
cstr m_notdir, "Not a directory."
cstr m_top, "This is the top: nkdu shows only what is below it."
cstr m_kept, "Not deleted."
cstr m_nothing, "Nothing to delete here."
cstr m_deleting, " Deleting ..."
s_size: db "size", 0
s_name: db "name", 0
s_entry: db "entry", 0
s_entries: db "entries", 0

section .text

; put_text(s, width) -> rax = columns written: s, cut to `width` columns
;   (control characters and broken UTF-8 as '?')
proc put_text, s, width
    uses rbx, r12, r13, r14
    mov rbx, [s]
    xor r12d, r12d                      ; columns used
    .while byte [rbx] != 0
        utf8_decode rbx
        mov r13, rdx                    ; its bytes
        .if rax u< 32
            mov eax, 0xFFFD
        .elseif rax == 127
            mov eax, 0xFFFD
        .endif
        .if rax == 0xFFFD
            mov r14, 1
            lea rax, [r12 + 1]
            .break rax u> qword [width]
            ccall addch, '?'
        .else
            char_width rax
            mov r14, rax
            add rax, r12
            .break rax u> qword [width]
            ccall addnstr, rbx, r13
        .endif
        add r12, r14
        add rbx, r13
    .endw
    mov rax, r12
endproc

; put_tail(s, width) - s cut to `width` columns from the left ("...end")
proc put_tail, s, width
    uses rbx, r12
    mov rbx, [s]
    str_width rbx
    mov r12, rax
    .if r12 u> qword [width]
        mov rax, [width]
        .if rax u< 4
            invoke put_text, rbx, rax
            return
        .endif
        sub rax, 3
        mov [width], rax
        .while r12 u> qword [width]     ; drop characters from the front
            utf8_decode rbx
            add rbx, rdx
            char_width rax
            sub r12, rax
        .endw
        ccall addstr, dots
    .endif
    invoke put_text, rbx, qword [width]
endproc

; fill(row) - spaces from the cursor to the end of the row (in the
;   current attributes, unlike clrtoeol)
proc fill, row
    uses rbx
    ccall getcurx, qword [stdscr]
    movsxd rbx, eax
    .while rbx < qword [ncols]
        ccall addch, ' '
        inc rbx
    .endw
endproc

; nkids() -> rax = entries in the current directory
proc nkids
    mov rax, [cur]
    mov rax, [rax + Node.kids]
    mov rax, [rax + Vec.len]
endproc

; kid(i) -> rax = the i-th entry of the current directory
proc kid, i
    mov rax, [cur]
    mov rax, [rax + Node.kids]
    mov rax, [rax + Vec.data]
    mov rcx, [i]
    mov rax, [rax + rcx*8]
endproc

; draw_entry(row, node, selected)
proc draw_entry, row, node, selected
    uses rbx, r12, r13
    local barw, bar:16
    mov rbx, [node]
    .if qword [selected] != 0
        ccall attron, A_REVERSE
    .endif
    ; the mark: ! unreadable, . something below unreadable, H counted
    ; under another name, @ symbolic link
    mov r12d, ' '
    mov rax, [rbx + Node.flags]
    .if qword [rbx + Node.type] == DT_LNK
        mov r12d, '@'
    .endif
    test rax, F_HLINK
    .if !zero
        mov r12d, 'H'
    .endif
    test rax, F_SUBERR
    .if !zero
        mov r12d, '.'
    .endif
    test rax, F_ERROR
    .if !zero
        mov r12d, '!'
    .endif
    invoke human, qword [rbx + Node.size], sizebuf
    mvprint qword [row], 0, "%c%10s ", r12, sizebuf
    mov r13, 12                         ; columns used
    ; the graph: the share of the directory shown
    .if qword [ncols] >= 30
        mov r12, [cur]
        mov r12, [r12 + Node.size]
        .if qword [graph] != GRAPH_BAR
            xor eax, eax
            .if r12 != 0
                mov rax, [rbx + Node.size]
                mov rcx, 1000
                mul rcx
                div r12                 ; tenths of a percent
            .endif
            xor edx, edx
            mov rcx, 10
            div rcx
            mvprint qword [row], r13, "%3d.%d%% ", rax, rdx
            add r13, 7
        .endif
        .if qword [graph] != GRAPH_PERCENT
            mov qword [barw], 10
            .if qword [ncols] < 60
                mov qword [barw], 5     ; a short bar on a narrow screen
            .endif
            xor eax, eax
            .if r12 != 0                ; filled = size * width / total, rounded
                mov rax, [rbx + Node.size]
                mul qword [barw]
                shl rax, 1
                add rax, r12
                lea rcx, [r12 + r12]
                div rcx
            .endif
            mov byte [bar], '['
            xor ecx, ecx
            .while rcx < qword [barw]
                mov dl, ' '
                .if rcx < rax
                    mov dl, '#'
                .endif
                mov [bar + rcx + 1], dl
                inc rcx
            .endw
            mov word [bar + rcx + 1], ']' | (' ' << 8)
            mov byte [bar + rcx + 3], 0
            lea rax, [bar]
            mvprint qword [row], r13, "%s", rax
            mov rax, [barw]
            lea r13, [r13 + rax + 3]
        .endif
    .endif
    ; the name, '/' after a directory
    mov rax, [ncols]
    sub rax, r13
    .if qword [rbx + Node.kids] != 0
        dec rax
    .endif
    .if rax > 0
        lea rcx, [rbx + Node.name]
        invoke put_text, rcx, rax
        .if qword [rbx + Node.kids] != 0
            ccall addch, '/'
        .endif
    .endif
    .if qword [selected] != 0
        invoke fill, qword [row]
        ccall attroff, A_REVERSE
    .endif
endproc

; draw() - the whole screen
proc draw
    uses rbx, r12, r13
    ccall erase
    curses_size
    mov [nrows], rax
    mov [ncols], rdx
    sub rax, 3
    .if rax < 0
        xor eax, eax
    .endif
    mov [listrows], rax
    ; keep the selection on the screen
    invoke nkids
    mov rbx, rax
    mov rax, [sel]
    .if rax >= rbx
        lea rax, [rbx - 1]
    .endif
    .if rax < 0
        xor eax, eax
    .endif
    mov [sel], rax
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
    mov rax, rbx
    sub rax, [listrows]
    .if rax < 0
        xor eax, eax
    .endif
    .if qword [offset] > rax
        mov [offset], rax
    .endif
    ; row 0: where we are
    ccall attron, COLOR_PAIR(PAIR_HEAD) | A_BOLD
    ccall move, 0, 0
    ccall addch, ' '
    invoke node_path, qword [cur], pathbuf, PATH_MAX
    mov rax, [ncols]
    sub rax, 2
    .if rax > 0
        invoke put_tail, pathbuf, rax
    .endif
    invoke fill, 0
    ccall attroff, COLOR_PAIR(PAIR_HEAD) | A_BOLD
    ; row 1: the total
    .if qword [nrows] > 1
        mov r12, [cur]
        invoke human, qword [r12 + Node.size], sizebuf
        lea rcx, [s_size]
        .if qword [order] == SORT_NAME
            lea rcx, [s_name]
        .endif
        sprint totbuf, 256, " Total %s, %d items  (by %s)", sizebuf, qword [r12 + Node.items], rcx
        ccall move, 1, 0
        invoke put_text, totbuf, qword [ncols]
    .endif
    ; the entries
    .if rbx == 0
        .if qword [listrows] > 0
            ccall move, 2, 0
            mov r12, [cur]
            mov rax, [r12 + Node.flags]
            and rax, F_ERROR
            .if rax != 0
                invoke put_text, m_unread, qword [ncols]
            .else
                invoke put_text, m_empty, qword [ncols]
            .endif
        .endif
    .endif
    xor r12d, r12d
    .while r12 < qword [listrows]
        mov r13, [offset]
        add r13, r12
        .break r13 >= rbx
        invoke kid, r13
        xor ecx, ecx
        .if r13 == qword [sel]
            mov ecx, 1
        .endif
        lea rdx, [r12 + 2]
        invoke draw_entry, rdx, rax, rcx
        inc r12
    .endw
    ; the last row
    .if qword [nrows] > 2
        mov rbx, [nrows]
        dec rbx
        ccall move, rbx, 0
        .if qword [message] != 0
            ccall attron, COLOR_PAIR(PAIR_ASK)
            ccall addch, ' '
            mov rax, [ncols]
            dec rax
            invoke put_text, qword [message], rax
            invoke fill, rbx
            ccall attroff, COLOR_PAIR(PAIR_ASK)
        .else
            ccall attron, COLOR_PAIR(PAIR_HEAD)
            invoke put_text, help_text, qword [ncols]
            invoke fill, rbx
            ccall attroff, COLOR_PAIR(PAIR_HEAD)
        .endif
    .endif
    ccall refresh
endproc

; sort_keep() - sort the current directory, the same entry selected
proc sort_keep
    uses rbx, r12
    xor ebx, ebx
    invoke nkids
    .if rax != 0
        .if qword [sel] u< rax
            invoke kid, qword [sel]
            mov rbx, rax
        .endif
    .endif
    invoke kids_sort, qword [cur], qword [order]
    invoke select_node, rbx
endproc

; select_node(node) - select this entry of the current directory (if there)
proc select_node, node
    uses rbx, r12
    invoke nkids
    mov r12, rax
    xor ebx, ebx
    .while rbx < r12
        invoke kid, rbx
        .if rax == qword [node]
            mov [sel], rbx
            .break
        .endif
        inc rbx
    .endw
endproc

; ask(question) -> rax = 1 if the answer is y
proc ask, question
    mov rax, [question]
    mov [message], rax
    invoke draw
    mov qword [message], 0
    curses_key
    .if rax == 'y'
        return 1
    .endif
    .if rax == 'Y'
        return 1
    .endif
    return 0
endproc

; errtext(err) -> rax = the reason for -errno
proc errtext, err
    mov rdi, [err]
    neg rdi
    call nk_errno_str
endproc

; do_delete() - d: ask, remove, update the tree
proc do_delete
    uses rbx, r12, r13
    invoke nkids
    .if rax == 0
        mov qword [message], m_nothing
        return
    .endif
    invoke kid, qword [sel]
    mov rbx, rax
    invoke human, qword [rbx + Node.size], sizebuf
    lea rcx, [rbx + Node.name]
    .if qword [rbx + Node.kids] != 0
        lea rdx, [s_entries]
        .if qword [rbx + Node.items] == 1
            lea rdx, [s_entry]
        .endif
        sprint msgbuf, 1024, "Delete %s/ and all in it (%d %s, %s)? y/N", rcx, qword [rbx + Node.items], rdx, sizebuf
    .else
        sprint msgbuf, 1024, "Delete %s (%s)? y/N", rcx, sizebuf
    .endif
    invoke ask, msgbuf
    .if rax == 0
        mov qword [message], m_kept
        return
    .endif
    mov qword [message], m_deleting
    invoke draw
    mov qword [message], msgbuf
    invoke delete_node, rbx
    lea r12, [rbx + Node.name]
    .if rax == 0
        mov r13, [rbx + Node.size]
        invoke node_free_kids, rbx
        invoke human, r13, sizebuf
        sprint msgbuf, 1024, "Deleted %s: %s freed.", r12, sizebuf
    .elseif rax == 1
        sprint msgbuf, 1024, "%s has changed since the scan: not deleted.", r12
    .else
        ; part of it may be gone: read it again from the disk
        mov r13, [rbx + Node.size]
        invoke node_path, rbx, pathbuf, PATH_MAX
        invoke scan_rescan, rbx, pathbuf
        mov rbx, rax                    ; what is left of it (or 0)
        .if rax != 0
            sub r13, [rax + Node.size]
        .endif
        invoke human, r13, sizebuf
        invoke errtext, qword [del_error]
        sprint msgbuf, 1024, "Could not delete all of %s: %s (%d not removed; %s freed).", r12, rax, qword [del_failed], sizebuf
        invoke kids_sort, qword [cur], qword [order]
        invoke select_node, rbx
    .endif
endproc

; browse() - the screen, until q
proc browse
    uses rbx, r12, r13
    curses_start
    ccall curs_set, 0
    curses_color PAIR_HEAD, COLOR_BLACK, COLOR_CYAN
    curses_color PAIR_ASK, COLOR_BLACK, COLOR_YELLOW
    mov rax, [top_node]
    mov [cur], rax
    invoke kids_sort, rax, qword [order]
    .while 1
        invoke draw
        mov qword [message], 0
        curses_key
        mov rbx, rax
        invoke nkids
        mov r12, rax                    ; entries
        mov r13, [sel]
        .if rbx == 'q'
            .break
        .elseif rbx == KEY_DOWN
            inc r13
        .elseif rbx == 'j'
            inc r13
        .elseif rbx == KEY_UP
            dec r13
        .elseif rbx == 'k'
            dec r13
        .elseif rbx == KEY_NPAGE
            add r13, [listrows]
        .elseif rbx == KEY_PPAGE
            sub r13, [listrows]
        .elseif rbx == KEY_HOME
            xor r13d, r13d
        .elseif rbx == KEY_END
            lea r13, [r12 - 1]
        .elseif rbx == 's'
            xor qword [order], 1
            invoke sort_keep
            .continue
        .elseif rbx == 'g'
            mov rax, [graph]
            inc rax
            .if rax > GRAPH_BOTH
                xor eax, eax
            .endif
            mov [graph], rax
            .continue
        .elseif rbx == 'd'
            invoke do_delete
            .continue
        .elseif rbx == KEY_LEFT
            invoke go_up
            .continue
        .elseif rbx == KEY_BACKSPACE
            invoke go_up
            .continue
        .elseif rbx == 127
            invoke go_up
            .continue
        .elseif rbx == 8
            invoke go_up
            .continue
        .elseif rbx == KEY_RIGHT
            invoke go_in
            .continue
        .elseif rbx == 10
            invoke go_in
            .continue
        .elseif rbx == 13
            invoke go_in
            .continue
        .elseif rbx == KEY_ENTER
            invoke go_in
            .continue
        .endif
        .if r13 >= r12
            lea r13, [r12 - 1]
        .endif
        .if r13 < 0
            xor r13d, r13d
        .endif
        mov [sel], r13
    .endw
    curses_end
endproc

; go_in() - open the selected directory
proc go_in
    invoke nkids
    .if rax == 0
        return
    .endif
    invoke kid, qword [sel]
    .if qword [rax + Node.kids] == 0
        mov qword [message], m_notdir
        return
    .endif
    mov [cur], rax
    mov qword [sel], 0
    mov qword [offset], 0
    invoke kids_sort, rax, qword [order]
endproc

; go_up() - back to the parent directory, the one we were in selected
proc go_up
    uses rbx
    mov rbx, [cur]
    mov rax, [rbx + Node.parent]
    .if rax == 0
        mov qword [message], m_top
        return
    .endif
    mov [cur], rax
    mov qword [offset], 0
    invoke kids_sort, rax, qword [order]
    invoke select_node, rbx
endproc

section .rodata
dots:    db "...", 0
bar_end: db "] ", 0
cstr m_empty, "  (empty directory)"
cstr m_unread, "  (could not be read)"
