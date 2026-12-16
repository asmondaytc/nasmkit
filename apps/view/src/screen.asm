; screen.asm - drawing the text and the status line, and the search prompt
%include "view.inc"

%define EXP_MAX 4000                    ; display bytes kept per line

section .bss
top:         resq 1                     ; first line shown (0-based)
left:        resq 1                     ; first column shown
numbers:     resq 1                     ; 1 = show line numbers
pattern:     resb 256                   ; search text (NUL-terminated)
pattern_len: resq 1                     ; 0 = no search yet
message:     resq 1                     ; status-line message, or 0
file_name:   resq 1
text_rows:   resq 1                     ; screen rows for text
cols:        resq 1
expanded:    resb EXP_MAX + 8           ; the line with tabs expanded
marks:       resb EXP_MAX + 8           ; 1 = byte is inside a match
status:      resb 512

section .text

; expand(ptr) -> rax = bytes in `expanded`: tabs become spaces up to the
;   next multiple of 8 columns, control characters and invalid UTF-8 '?'.
;   Columns are counted with char_width, so CJK characters and emoji (2
;   columns) and combining accents (0) keep the tab stops right.
proc expand, ptr
    uses rbx, r12, r13, r14
    mov rbx, [ptr]
    xor r12d, r12d                      ; bytes out
    xor r13d, r13d                      ; display column
    .while r12 u< EXP_MAX - 8
        .break byte [rbx] == 0
        utf8_decode rbx
        add rbx, rdx
        mov r14, rdx                    ; its bytes
        .if rax == 9
            .repeat
                mov byte [expanded + r12], ' '
                inc r12
                inc r13
                mov ecx, r13d
                and ecx, 7
            .until ecx == 0
            .continue
        .endif
        .if rax u< 32
            mov eax, 0xFFFD
        .elseif rax == 127
            mov eax, 0xFFFD
        .endif
        .if rax == 0xFFFD               ; (a real U+FFFD shows as '?' too)
            mov byte [expanded + r12], '?'
            inc r12
            inc r13
            .continue
        .endif
        char_width rax
        add r13, rax
        mov rcx, rbx
        sub rcx, r14                    ; copy the character's bytes
        lea rdx, [expanded + r12]
        mem_copy rdx, rcx, r14
        add r12, r14
    .endw
    mov rax, r12
endproc

; mark_matches(n) - marks[i] = 1 for the bytes of every match of pattern
proc mark_matches, n
    uses rbx, r12
    mem_set marks, 0, qword [n]
    mov r12, [pattern_len]
    .if r12 == 0
        return
    .endif
    xor ebx, ebx
    .while 1
        mov rax, rbx
        add rax, r12
        .break rax u> qword [n]
        lea rcx, [expanded + rbx]
        mem_eq rcx, pattern, r12
        .if rax != 0
            lea rcx, [marks + rbx]
            mem_set rcx, 1, r12
            add rbx, r12
        .else
            inc rbx
        .endif
    .endw
endproc

; draw_line(row, index)
proc draw_line, row, index
    uses rbx, r12, r13, r14, r15
    local nbytes, x, hilite, visible, len, width
    mov qword [x], 0
    .if qword [numbers] != 0
        ccall attron, COLOR_PAIR(PAIR_DIM)
        mov rax, [index]
        inc rax
        mvprint qword [row], 0, "%6d ", rax
        ccall attroff, COLOR_PAIR(PAIR_DIM)
        mov qword [x], 7
    .endif
    vec_at lines, qword [index]
    invoke expand, qword [rax + Line.ptr]
    mov [nbytes], rax
    invoke mark_matches, rax
    ccall move, qword [row], qword [x]
    mov r14, [cols]
    sub r14, [x]                        ; columns available
    add r14, [left]                     ; first column NOT shown
    mov qword [hilite], 0
    mov qword [visible], 0
    xor ebx, ebx                        ; byte index
    xor r12d, r12d                      ; display column of this character
    .while rbx u< qword [nbytes]
        lea rax, [expanded + rbx]
        utf8_decode rax
        mov [len], rdx
        char_width rax
        mov [width], rax
        ; switch the match color where the marks change
        movzx r13d, byte [marks + rbx]
        .if r13 != qword [hilite]
            mov [hilite], r13
            .if r13 != 0
                ccall attron, COLOR_PAIR(PAIR_MATCH) | A_BOLD
            .else
                ccall attroff, COLOR_PAIR(PAIR_MATCH) | A_BOLD
            .endif
        .endif
        mov r15, r12
        add r15, [width]                ; column after this character
        .if qword [width] == 0
            ; a combining mark: shown with the character before it
            .if qword [visible] != 0
                lea rax, [expanded + rbx]
                ccall addnstr, rax, qword [len]
            .endif
        .elseif r15 u> r14
            ; does not fit at the right edge: fill what is left, stop
            .while r12 u< r14
                .if r12 u>= qword [left]
                    ccall addch, ' '
                .endif
                inc r12
            .endw
            .break
        .elseif r12 u>= qword [left]
            mov qword [visible], 1
            lea rax, [expanded + rbx]
            ccall addnstr, rax, qword [len]
        .else
            mov qword [visible], 0
            ; cut by the left edge: its visible half as spaces
            .while r15 u> qword [left]
                ccall addch, ' '
                dec r15
            .endw
        .endif
        add r12, [width]
        add rbx, [len]
    .endw
    .if qword [hilite] != 0
        ccall attroff, COLOR_PAIR(PAIR_MATCH) | A_BOLD
    .endif
endproc

; draw_status(row) - name, position and percentage, or the message
proc draw_status, row
    uses rbx, r12
    mov rbx, [lines + Vec.len]
    .if qword [message] != 0
        sprint status, 512, " %s", qword [message]
    .elseif rbx == 0
        sprint status, 512, " %s  (empty)", qword [file_name]
    .else
        mov rax, [top]
        add rax, [text_rows]            ; last line shown (1-based) ...
        .if rax u> rbx
            mov rax, rbx                ; ... at most the last line
        .endif
        mov r12, rax
        imul rax, rax, 100
        xor edx, edx
        div rbx
        mov rcx, [top]
        inc rcx
        sprint status, 512, " %s  lines %d-%d of %d  %d%%", qword [file_name], rcx, r12, rbx, rax
    .endif
    mov rbx, rax                        ; length
    ccall attron, COLOR_PAIR(PAIR_STATUS) | A_BOLD
    mvprint qword [row], 0, "%s", status
    .while rbx u< qword [cols]                ; fill the row
        ccall addch, ' '
        inc rbx
    .endw
    ccall attroff, COLOR_PAIR(PAIR_STATUS) | A_BOLD
endproc

; screen_draw() - the whole screen
proc screen_draw
    uses rbx, r12
    ccall erase
    curses_size
    mov [cols], rdx
    dec rax
    mov [text_rows], rax
    xor ebx, ebx
    .while rbx < qword [text_rows]
        mov r12, [top]
        add r12, rbx
        .if r12 u< qword [lines + Vec.len]
            invoke draw_line, rbx, r12
        .else
            ccall attron, COLOR_PAIR(PAIR_DIM)
            mvprint rbx, 0, "~"
            ccall attroff, COLOR_PAIR(PAIR_DIM)
        .endif
        inc rbx
    .endw
    invoke draw_status, qword [text_rows]
    ccall refresh
endproc

; screen_prompt() -> rax = 1 if a new pattern was typed (Enter), 0 if
;   cancelled (Esc, or Enter on an empty line)
proc screen_prompt
    uses rbx
    xor ebx, ebx                        ; length typed
    mov byte [pattern + 256 - 1], 0
    ccall curs_set, 1
    .while 1
        mov byte [status + rbx], 0
        ccall move, qword [text_rows], 0
        ccall clrtoeol
        mvprint qword [text_rows], 0, "/%s", status
        ccall refresh
        curses_key
        .if rax == 10
            .break
        .elseif rax == 13
            .break
        .elseif rax == KEY_ENTER
            .break
        .elseif rax == 27
            xor ebx, ebx
            .break
        .elseif rax == KEY_BACKSPACE
            .if rbx != 0
                dec rbx
            .endif
        .elseif rax == 127
            .if rbx != 0
                dec rbx
            .endif
        .elseif rax >= ' '
            .if rax <= 255
                .if rbx < 250
                    mov [status + rbx], al
                    inc rbx
                .endif
            .endif
        .endif
    .endw
    ccall curs_set, 0
    .if rbx == 0
        return 0
    .endif
    mov byte [status + rbx], 0
    str_copy pattern, status, 256
    mov [pattern_len], rbx
    return 1
endproc
