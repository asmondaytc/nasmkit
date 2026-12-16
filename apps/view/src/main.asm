; main.asm - view: a file viewer for the terminal (ncurses)
;
;   view [-n] FILE
;
; Keys: Down/j/Enter one line on, Up/k back, Space/PgDn/f a page on,
;       PgUp/b a page back, Home/g first line, End/G last line,
;       Left/Right scroll sideways, / search, n next match, N previous,
;       l line numbers on/off, q quit.
%include "view.inc"
%include "args.inc"
%include "debug.inc"

section .text
global main

; scroll_to(line) - top = line, kept within 0 .. lines - text rows
proc scroll_to, line
    mov rax, [lines + Vec.len]
    sub rax, [text_rows]
    .if rax < 0
        xor eax, eax
    .endif
    mov rcx, [line]
    .if rcx > rax
        mov rcx, rax
    .endif
    .if rcx < 0
        xor ecx, ecx
    .endif
    mov [top], rcx
endproc

; find(from, step) - jump to the next match; message if there is none
proc find, from, step
    .if qword [pattern_len] == 0
        mov qword [message], msg_no_pattern
        return
    .endif
    invoke text_find, qword [from], qword [step], pattern
    .if rax < 0
        mov qword [message], msg_not_found
    .else
        invoke scroll_to, rax
    .endif
endproc

cfunc main
    args_init_main
    crash_report
    arg 1
    .if rax != 0
        str_eq rax, "-n"
        .if rax != 0
            mov qword [numbers], 1
        .endif
    .endif
    mov rbx, [nk_argc]
    dec rbx
    sub rbx, [numbers]                  ; file arguments left
    .if rbx != 1
        eprint "usage: view [-n] FILE\n"
        mov eax, 2
        cret
    .endif
    mov rax, [numbers]
    inc rax
    arg rax
    mov [file_name], rax
    mov rbx, rax
    invoke text_load, rax
    .if rax < 0
        mov r12, rax
        eprint "view: %s: ", rbx
        mov rax, r12
        eprint_errno                    ; "No such file or directory" ...
        eprint_lit 10
        mov eax, 1
        cret
    .endif

    ; the status line shows the name without its directories
    mov rax, [file_name]
    .while byte [rax] != 0
        .if byte [rax] == '/'
            lea rcx, [rax + 1]
            mov [file_name], rcx
        .endif
        inc rax
    .endw

    curses_start
    ccall curs_set, 0
    curses_color PAIR_STATUS, COLOR_BLACK, COLOR_GREEN
    curses_color PAIR_DIM, COLOR_GREEN, COLOR_DEFAULT
    curses_color PAIR_MATCH, COLOR_BLACK, COLOR_YELLOW

    .while 1
        invoke scroll_to, qword [top]   ; (the window may have changed size)
        invoke screen_draw
        mov qword [message], 0
        curses_key
        mov rbx, rax
        mov r12, [text_rows]            ; a page
        mov r13, [top]
        .if rbx == 'q'
            .break
        .elseif rbx == KEY_DOWN
            inc r13
        .elseif rbx == 'j'
            inc r13
        .elseif rbx == 10
            inc r13
        .elseif rbx == KEY_UP
            dec r13
        .elseif rbx == 'k'
            dec r13
        .elseif rbx == ' '
            add r13, r12
        .elseif rbx == KEY_NPAGE
            add r13, r12
        .elseif rbx == 'f'
            add r13, r12
        .elseif rbx == KEY_PPAGE
            sub r13, r12
        .elseif rbx == 'b'
            sub r13, r12
        .elseif rbx == KEY_HOME
            xor r13d, r13d
        .elseif rbx == 'g'
            xor r13d, r13d
        .elseif rbx == KEY_END
            mov r13, [lines + Vec.len]
        .elseif rbx == 'G'
            mov r13, [lines + Vec.len]
        .elseif rbx == KEY_RIGHT
            add qword [left], 8
        .elseif rbx == KEY_LEFT
            .if qword [left] >= 8
                sub qword [left], 8
            .endif
        .elseif rbx == 'l'
            xor qword [numbers], 1
        .elseif rbx == '/'
            invoke screen_prompt
            .if rax != 0
                invoke find, r13, 1
            .endif
            .continue
        .elseif rbx == 'n'
            inc r13
            invoke find, r13, 1
            .continue
        .elseif rbx == 'N'
            dec r13
            invoke find, r13, -1
            .continue
        .endif
        invoke scroll_to, r13
    .endw

    curses_end
    xor eax, eax
    cret

section .rodata
cstr msg_no_pattern, "no search yet: press / and type what to find"
cstr msg_not_found, "not found"
