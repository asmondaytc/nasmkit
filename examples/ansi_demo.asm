; ansi_demo.asm - colors, cursor control and raw key input with ANSI escapes.
; No libraries: everything is syscalls plus libnasmkit. Press q to quit.

%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start

_start:
    term_alt_screen
    term_clear
    term_hide_cursor

    ; title bar
    term_bg BLUE
    term_fg_bright WHITE
    term_bold
    print_lit "  nasmkit ANSI demo  -  press keys, q quits  "
    term_reset

    ; color swatches on row 3, colors 0..7
    xor r12d, r12d
.swatch:
    mov r13, r12
    shl r13, 3                  ; col = 2 + 8 * color
    add r13, 2
    term_goto 3, r13
    lea rax, [r12 + 40]         ; background color code
    term_sgr rax
    print_lit "      "
    term_reset
    inc r12
    cmp r12, 8
    jb .swatch

    term_goto 5, 2
    term_fg GREEN
    print_lit "Last key code: "
    term_reset

    term_raw                    ; fails harmlessly if stdin is not a tty
.loop:
    read_key
    cmp rax, -1
    je .quit
    cmp rax, 'q'
    je .quit
    mov r12, rax
    term_goto 5, 17
    term_clear_eol
    term_fg_bright YELLOW
    print_udec r12
    term_reset
    jmp .loop

.quit:
    term_restore
    term_show_cursor
    term_main_screen
    print_lit "Bye.", 10
    sys_exit 0
