; curses_test.asm - the ncurses.inc helpers: curses_start, mvprint (with
; UTF-8 and formats), colors, curses_size, curses_key, and that the
; terminal is given back by curses_end, by fail, and after a crash.
; Text cut to columns (rows 4-22): curses_print, curses_addn,
; curses_addn_dots, curses_addn_tail and curses_addspan on 0..10 columns
; of a string with wide characters, an emoji and a combining accent;
; curses_pad and curses_fill (also after text that ends at the right edge,
; and in the bottom right corner). A resize draws everything again;
; the first other key ends the program.
%include "ncurses.inc"
%include "debug.inc"

%define PAIR_BAR 2

section .rodata
; "a日本😀éz": 1 + 2 + 2 + 2 + 1 + 0 + 1 = 9 columns
mixed: db "a", 0xE6, 0x97, 0xA5, 0xE6, 0x9C, 0xAC, 0xF0, 0x9F, 0x98, 0x80
       db "e", 0xCC, 0x81, "z", 0
; a tab, a control character, a broken byte, a cut-off sequence
broken: db "t", 9, "ab", 1, "c", 0xFF, "d", 0xE6, 0x97, 0
path: db "/home/user/日本/projects/nasmkit/apps/view/src/screen.asm", 0

section .text
global main

; draw() - the test screen for the current size
proc draw
    uses rbx, r12, r13, r14
    ccall erase
    curses_size
    mov r12, rax
    mov r13, rdx
    ccall attron, COLOR_PAIR(1) | A_BOLD
    mvprint 1, 2, "screen %d x %d", r12, r13
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    mvprint 3, 2, "héllo – %s %x %5d|", "text", 255, -42
    ccall move, 4, 2
    curses_print "print at the cursor: %d %s", 42, "here"
    curses_print "|%d", rax
    .if r13 >= 70
        ; rows 5-15: cut to 0..10 columns, then "|" and the columns used
        xor ebx, ebx
        .while rbx <= 10
            lea r14, [rbx + 5]
            mvprint r14, 0, "%2d ", rbx
            curses_addn mixed, rbx
            curses_print "|%d", rax
            ccall move, r14, 20
            curses_addn_dots mixed, rbx
            curses_print "|%d", rax
            ccall move, r14, 40
            curses_addn_tail mixed, rbx
            curses_print "|%d", rax
            ccall move, r14, 60
            curses_addspan mixed, -1, rbx, 4  ; skip rbx columns, draw 4
            mov r14, rdx
            curses_print "|%d,%d", rax, r14
            inc rbx
        .endw
        ; row 16: bytes that are not text; a span of 5 bytes ("a日" and
        ; one byte of 本, which shows as '?')
        ccall move, 16, 0
        curses_addn broken, 20
        curses_print "|%d ", rax
        curses_addspan mixed, 5, 0, 20
        curses_print "|%d ", rax
        curses_addn_tail path, 30
        curses_print "|%d", rax
    .endif
    ; row 18: curses_pad; row 19: a bar to the edge
    mvprint 18, 0, "x"
    curses_pad 5
    curses_print "y|%d", rax
    ccall move, 19, 2
    ccall attron, COLOR_PAIR(PAIR_BAR)
    curses_addn "selected", 20
    curses_fill
    mov rbx, rax
    ccall attroff, COLOR_PAIR(PAIR_BAR)
    ; row 20: text that ends exactly at the right edge, then curses_fill:
    ; nothing is written (row 21 stays empty); row 21 tells what came back
    mov rax, r13
    sub rax, 10
    ccall move, 20, rax
    ccall attron, COLOR_PAIR(PAIR_BAR)
    curses_addn "0123456789", 10
    curses_fill
    mov r14, rax
    ccall attroff, COLOR_PAIR(PAIR_BAR)
    ; row 22: a long text cut with "…" to the screen's width
    ccall move, 22, 0
    curses_addn_dots "the end of this line is cut with dots when the window is narrow: abcdefghijklmnop", r13
    ; row 23 (the last): a status line filled to the bottom right corner
    ccall move, 23, 0
    ccall attron, COLOR_PAIR(PAIR_BAR)
    curses_addn " status", r13
    curses_fill
    mov r12, rax
    curses_fill                         ; in the corner: nothing more
    ccall attroff, COLOR_PAIR(PAIR_BAR)
    mvprint 17, 0, "fill %d, edge %d, status %d, again %d", rbx, r14, r12, rax
    ccall refresh
endproc

cfunc main
    crash_report
    curses_start
    curses_color 1, COLOR_GREEN, COLOR_DEFAULT
    curses_color PAIR_BAR, COLOR_BLACK, COLOR_CYAN
    .repeat
        invoke draw
        curses_key
        mov rbx, rax
    .until rbx != KEY_RESIZE
    .if rbx == 'c'
        mov rax, [0]                    ; crash: the report must be readable
    .endif
    .if rbx == 'f'
        fail "stopped by fail"
    .endif
    curses_end
    print "key was %d\n", rbx
    xor eax, eax
    cret
