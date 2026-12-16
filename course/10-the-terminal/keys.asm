; keys.asm - lesson 10: reading single keys
; In raw mode every key arrives at once, without Enter; arrow keys arrive as
; escape sequences, which read_keycode turns into TK_UP and friends.
; Press keys; q quits. (Also works with keys piped in.)

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"

section .text
global _start

; show(code) - describe one key
proc show, code
    mov rax, [code]
    .if rax == TK_UP
        print "up arrow\n"
    .elseif rax == TK_DOWN
        print "down arrow\n"
    .elseif rax == TK_LEFT
        print "left arrow\n"
    .elseif rax == TK_RIGHT
        print "right arrow\n"
    .elseif rax == TK_HOME
        print "Home\n"
    .elseif rax == TK_DELETE
        print "Delete\n"
    .elseif rax == TK_ESC
        print "Esc on its own\n"
    .elseif rax == 10 || rax == 13
        print "Enter\n"
    .elseif rax == 127
        print "Backspace\n"
    .elseif rax u< 32
        add rax, '@'
        print "Ctrl+%c\n", rax
    .else
        print "'%c' (%d)\n", rax, rax
    .endif
endproc

_start:
    term_raw                        ; (does nothing if stdin is not a terminal)
    .while 1
        read_keycode                ; rax = key, or -1 at the end of input
        .break rax == -1 || rax == 'q'
        invoke show, rax
    .endw
    term_restore
    sys_exit 0
