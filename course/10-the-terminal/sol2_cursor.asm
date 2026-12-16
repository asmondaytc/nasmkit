; sol2_cursor.asm - lesson 10, exercise 2: move an @ with the arrow keys
; (or h j k l) inside a 20 x 6 box; q quits. In a terminal the box is
; redrawn after every key; with keys piped in, only the end result is shown.

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"
%include "str.inc"

%define BW 20
%define BH 6

section .bss
x:      resq 1
y:      resq 1
tty:    resq 1                          ; 1 = draw as we go
row:    resb BW + 3

section .text
global _start

proc draw
    uses rbx, r12
    .if qword [tty]
        term_home
    .endif
    mov byte [row], '+'
    mem_set row + 1, '-', BW
    mov byte [row + BW + 1], '+'
    mov byte [row + BW + 2], 10
    sys_write STDOUT, row, BW + 3
    xor r12d, r12d
    .while r12 < BH
        mov byte [row], '|'
        mem_set row + 1, ' ', BW
        mov byte [row + BW + 1], '|'
        .if r12 == [y]
            mov rax, [x]
            mov byte [row + 1 + rax], '@'
        .endif
        sys_write STDOUT, row, BW + 3
        inc r12
    .endw
    mov byte [row], '+'
    mem_set row + 1, '-', BW
    mov byte [row + BW + 1], '+'
    sys_write STDOUT, row, BW + 3
    print "x %d, y %d\n", qword [x], qword [y]
endproc

_start:
    term_raw
    .if rax == 0
        mov qword [tty], 1
        term_alt_screen
        term_hide_cursor
        term_clear
        invoke draw
    .endif
    .while 1
        read_keycode
        .break rax == 'q' || rax == -1
        ; (a condition joins with && or with ||, never both: so nest)
        .if rax == TK_LEFT || rax == 'h'
            .if qword [x] > 0
                dec qword [x]
            .endif
        .elseif rax == TK_RIGHT || rax == 'l'
            .if qword [x] < BW - 1
                inc qword [x]
            .endif
        .elseif rax == TK_UP || rax == 'k'
            .if qword [y] > 0
                dec qword [y]
            .endif
        .elseif rax == TK_DOWN || rax == 'j'
            .if qword [y] < BH - 1
                inc qword [y]
            .endif
        .endif
        .if qword [tty]
            invoke draw
        .endif
    .endw
    .if qword [tty]
        term_cleanup
    .else
        invoke draw
    .endif
    sys_exit 0
