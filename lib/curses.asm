; =============================================================================
;  lib/curses.asm - runtime for the ncurses.inc macros               (nasmkit)
; =============================================================================
;  long nk_curses_start(void)   setlocale + initscr + cbreak + noecho +
;                               keypad + colors; installs nk_curses_cleanup
;                               as nk_exit_hook; rax = stdscr
;  void nk_curses_end(void)     endwin, and the exit hook is removed
;  void nk_curses_cleanup(void) endwin if curses is active (any time, also
;                               from the crash handler); rax = 0
;  long nk_curses_vprint(row, col, fmt, args*, nargs)
;                               format with nasmkit's formatter, then
;                               mvaddstr; rax = what mvaddstr returned
;                               row < 0: at the cursor (curses_print)
;  long nk_curses_key(void)     getch, sign-extended (ERR = -1)
;
;  Text cut to a number of columns (UTF-8: char_width, so CJK and emoji
;  take 2 columns, combining marks 0; control characters and broken UTF-8
;  show as '?'); all draw at the cursor of stdscr:
;  long nk_curses_addspan(ptr, len, skip, cols)
;                               len bytes (-1 = up to the NUL); the first
;                               `skip` columns of the text are left out
;                               (scrolled sideways), then at most `cols`
;                               columns drawn. A wide character cut by
;                               either edge leaves spaces. rax = columns
;                               drawn, rdx = what is left of `skip`
;  long nk_curses_addn(s, cols)       nk_curses_addspan(s, -1, 0, cols)
;  long nk_curses_addn_dots(s, cols)  ... ending in "…" when cut
;  long nk_curses_addn_tail(s, cols)  "…" and the END of s when cut
;  long nk_curses_pad(n)        n spaces; rax = n (0 if n <= 0)
;  long nk_curses_fill(void)    spaces to the right edge; rax = how many.
;                               Nothing if the kit's last drawing ended at
;                               the right edge (curses then has moved the
;                               cursor to the next row already)
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "ncurses.inc"

extern nk_vsprint, nk_exit_hook
extern nk_utf8_decode, nk_char_width
extern setlocale

%define LC_ALL 6
%define SPACES 64

section .data
; where the cursor stood after the kit's last drawing that reached the
; right edge (curses wraps the cursor to the next row then), or -1
edge_y: dq -1
edge_x: dq -1

section .bss
linebuf: resb 1024

section .rodata
empty: db 0
dots:  db 0xE2, 0x80, 0xA6, 0           ; "…" (U+2026, one column)
qmark: db "?", 0
spaces: times SPACES db ' '

section .text
global nk_curses_start, nk_curses_end, nk_curses_cleanup
global nk_curses_vprint, nk_curses_key
global nk_curses_addspan, nk_curses_addn, nk_curses_addn_dots
global nk_curses_addn_tail, nk_curses_pad, nk_curses_fill

nk_curses_start:
    push rbx
    ccall setlocale, LC_ALL, empty      ; UTF-8 text shows as characters
    ccall initscr
    mov rbx, rax
    ccall cbreak                        ; keys arrive at once
    ccall noecho                        ; and are not printed
    ccall keypad, rbx, TRUE             ; arrows and F keys as KEY_*
    ccall has_colors
    movzx eax, al                       ; bool
    .if eax != 0
        ccall start_color
        ccall use_default_colors        ; color -1 = the terminal's own
    .endif
    lea rax, [nk_curses_cleanup]
    mov [nk_exit_hook], rax             ; die / quit / a crash restore it
    mov rax, rbx
    pop rbx
    ret

nk_curses_end:
    mov qword [nk_exit_hook], 0
    ; fall through
nk_curses_cleanup:
    push rbp
    mov rbp, rsp
    and rsp, -16                        ; may be called with any alignment
    call isendwin
    test al, al                         ; a C bool: only al is defined
    jnz .done
    call endwin
.done:
    xor eax, eax
    leave
    ret

; nk_curses_vprint(rdi = row, rsi = col, rdx = fmt, rcx = args*, r8 = nargs)
;   row < 0: at the cursor
nk_curses_vprint:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    lea rdi, [linebuf]
    mov esi, 1024
    ; rdx = fmt, rcx = args, r8 = nargs: nk_vsprint's order already
    call nk_vsprint
    lea rbx, [linebuf]
    .if r12 >= 0
        ccall move, r12, r13
        .if eax == ERR                  ; outside the window: nothing drawn
            mov rax, ERR
            jmp .out
        .endif
    .endif
    ccall getcury, qword [stdscr]
    movsxd r14, eax                     ; the row before
    ccall addstr, rbx
    movsxd r15, eax
    ; reached the right edge: wrapped to the start of a row below, or
    ; stopped in the bottom right corner (curses says ERR there)
    mov qword [edge_y], -1
    ccall getcury, qword [stdscr]
    movsxd r12, eax
    ccall getcurx, qword [stdscr]
    movsxd r13, eax
    .if r12 != r14 && r13 == 0
        call remember_edge
    .elseif r15 == ERR
        ccall getmaxx, qword [stdscr]
        movsxd rax, eax
        dec rax
        .if r13 == rax
            call remember_edge
        .endif
    .endif
    mov rax, r15
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; remember_edge() - the cursor stands after text that reached the right edge
remember_edge:
    push rbx
    ccall getcury, qword [stdscr]
    movsxd rbx, eax
    ccall getcurx, qword [stdscr]
    movsxd rax, eax
    mov [edge_y], rbx
    mov [edge_x], rax
    pop rbx
    ret

; edge_after(x0, used) - remember the cursor if x0 + used reached the edge
proc edge_after, x0, used
    mov qword [edge_y], -1
    .if qword [used] > 0
        ccall getmaxx, qword [stdscr]
        movsxd rax, eax
        mov rcx, [x0]
        add rcx, [used]
        .if rcx >= rax
            call remember_edge
        .endif
    .endif
endproc

%define CH_ASK 0x100                    ; char_at: shown as '?'
%define CH_NUL 0x200                    ; char_at: the NUL byte

; char_at(p, end) -> rax = columns (0, 1, 2), plus CH_ASK if it must show
;   as '?' (control character, broken or cut-off UTF-8), plus CH_NUL for
;   the NUL; rdx = its bytes
proc char_at, p, end
    mov rdi, [p]
    call nk_utf8_decode
    mov rcx, [p]
    add rcx, rdx
    .if rcx u> qword [end]              ; the sequence runs past the end
        mov eax, 0xFFFD
        mov edx, 1
    .endif
    .if rax == 0
        mov eax, CH_NUL | CH_ASK | 1
        return
    .endif
    .if rax u< 32 || rax == 127 || rax == 0xFFFD
        mov eax, CH_ASK | 1
        return
    .endif
    push rdx
    push rdx
    mov rdi, rax
    call nk_char_width
    pop rdx
    pop rdx
endproc

; width_of(s) -> rax = columns of the NUL-terminated s, as addspan draws it
proc width_of, s
    uses rbx, r12
    mov rbx, [s]
    xor r12d, r12d
    .while 1
        invoke char_at, rbx, -1
        .break rax u>= CH_NUL
        and eax, 0xFF
        add r12, rax
        add rbx, rdx
    .endw
    mov rax, r12
endproc

; nk_curses_addspan(ptr, len, skip, cols) -> rax = columns drawn,
;   rdx = skip left over
proc nk_curses_addspan, ptr, len, skip, cols
    uses rbx, r12, r13, r14, r15
    local nulend, shown, nbytes, width, ask, x0
    mov rbx, [ptr]
    mov qword [nulend], 0
    mov r12, [len]
    .if r12 < 0
        mov qword [nulend], 1
        mov r12, -1                     ; no end but the NUL
    .else
        add r12, rbx
    .endif
    mov r13, [skip]
    .if r13 < 0
        xor r13d, r13d
    .endif
    mov r14, [cols]
    .if r14 < 0
        xor r14d, r14d
    .endif
    xor r15d, r15d                      ; columns drawn
    mov qword [shown], 0                ; the last character was drawn
    ccall getcurx, qword [stdscr]
    movsxd rax, eax
    mov [x0], rax
    .while rbx u< r12
        invoke char_at, rbx, r12
        .if rax u>= CH_NUL
            .break qword [nulend] != 0  ; the NUL ends a C string
        .endif
        mov [nbytes], rdx
        mov [ask], rax
        and qword [ask], CH_ASK
        and eax, 0xFF
        mov [width], rax
        .if rax == 0
            ; a combining mark: drawn with the character before it
            .if qword [shown] != 0
                ccall addnstr, rbx, qword [nbytes]
            .endif
        .elseif r13 != 0
            ; still left of the visible part
            mov qword [shown], 0
            .if rax u<= r13
                sub r13, rax
            .else
                ; cut by the left edge: its visible part as spaces
                sub rax, r13
                xor r13d, r13d
                mov rcx, r14
                sub rcx, r15
                .if rax u> rcx
                    mov rax, rcx
                .endif
                add r15, rax
                invoke nk_curses_pad, rax
            .endif
        .else
            lea rcx, [r15 + rax]
            .if rcx u> r14
                ; does not fit: spaces to the end, stop
                mov rax, r14
                sub rax, r15
                mov r15, r14
                invoke nk_curses_pad, rax
                .break
            .endif
            mov r15, rcx
            mov qword [shown], 1
            .if qword [ask] != 0
                ccall addnstr, qmark, 1
            .else
                ccall addnstr, rbx, qword [nbytes]
            .endif
        .endif
        add rbx, [nbytes]
    .endw
    invoke edge_after, qword [x0], r15
    mov rax, r15
    mov rdx, r13
endproc

; nk_curses_addn(s, cols) -> rax = columns drawn
proc nk_curses_addn, s, cols
    invoke nk_curses_addspan, qword [s], -1, 0, qword [cols]
endproc

; nk_curses_addn_dots(s, cols) -> rax = columns drawn: s, or as much of it
;   as fits before a "…" (then rax = cols)
proc nk_curses_addn_dots, s, cols
    uses rbx
    local x0
    ccall getcurx, qword [stdscr]
    movsxd rax, eax
    mov [x0], rax
    invoke width_of, qword [s]
    .if rax u<= qword [cols]
        invoke nk_curses_addspan, qword [s], -1, 0, qword [cols]
        return
    .endif
    .if qword [cols] <= 0
        return 0
    .endif
    mov rbx, [cols]
    dec rbx                             ; room for the "…"
    ; draw only characters that fit whole (no spaces for a cut wide one)
    invoke text_fit, qword [s], rbx
    invoke nk_curses_addspan, qword [s], rax, 0, rbx
    sub rbx, rax                        ; columns left over (0 or 1)
    ccall addstr, dots
    invoke nk_curses_pad, rbx
    invoke edge_after, qword [x0], qword [cols]
    mov rax, [cols]
endproc

; text_fit(s, cols) -> rax = bytes of s whose characters fit in cols
;   columns (with the combining marks that follow the last one)
proc text_fit, s, cols
    uses rbx, r12
    mov rbx, [s]
    xor r12d, r12d
    .while 1
        invoke char_at, rbx, -1
        .break rax u>= CH_NUL
        and eax, 0xFF
        add rax, r12
        .break rax u> qword [cols]
        mov r12, rax
        add rbx, rdx
    .endw
    mov rax, rbx
    sub rax, [s]
endproc

; nk_curses_addn_tail(s, cols) -> rax = columns drawn: s, or "…" and as
;   much of its end as fits (then rax = cols); for paths
proc nk_curses_addn_tail, s, cols
    uses rbx
    local x0
    ccall getcurx, qword [stdscr]
    movsxd rax, eax
    mov [x0], rax
    invoke width_of, qword [s]
    .if rax u<= qword [cols]
        invoke nk_curses_addspan, qword [s], -1, 0, qword [cols]
        return
    .endif
    .if qword [cols] <= 0
        return 0
    .endif
    mov rbx, [cols]
    dec rbx
    sub rax, rbx                        ; columns to leave out at the front
    push rax
    push rax
    ccall addstr, dots
    pop rax
    pop rax
    invoke nk_curses_addspan, qword [s], -1, rax, rbx
    lea rbx, [rax + 1]
    invoke edge_after, qword [x0], rbx
    mov rax, rbx
endproc

; nk_curses_pad(n) -> rax = spaces written (n, or 0 if n <= 0)
proc nk_curses_pad, n
    uses rbx, r12
    local x0
    mov rbx, [n]
    .if rbx <= 0
        return 0
    .endif
    ccall getcurx, qword [stdscr]
    movsxd rax, eax
    mov [x0], rax
    mov r12, rbx
    .while r12 > 0
        mov rax, r12
        .if rax > SPACES
            mov eax, SPACES
        .endif
        sub r12, rax
        ccall addnstr, spaces, rax
    .endw
    invoke edge_after, qword [x0], rbx
    mov rax, rbx
endproc

; nk_curses_fill() -> rax = spaces written up to the right edge
proc nk_curses_fill
    uses rbx, r12
    ccall getcury, qword [stdscr]
    movsxd rbx, eax
    ccall getcurx, qword [stdscr]
    movsxd r12, eax
    .if rbx == qword [edge_y] && r12 == qword [edge_x]
        ; the text before ended at the edge: this is the next row (or the
        ; bottom right corner), not space left on the row
        return 0
    .endif
    ccall getmaxx, qword [stdscr]
    movsxd rax, eax
    sub rax, r12
    invoke nk_curses_pad, rax
endproc

nk_curses_key:
    push rbp
    mov rbp, rsp
    and rsp, -16
    call getch
    movsxd rax, eax
    leave
    ret
