; life.asm - lesson 10: Conway's Game of Life in the terminal
;   life               watch it: Space pause, n one step, r random, q quit
;   life --steps N     no screen: run N generations, print the result
; A cell is born with exactly 3 live neighbours and survives with 2 or 3.

%include "proc.inc"
%include "term_ansi.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "random.inc"
%include "time.inc"

%define W 40
%define H 20

section .bss
cells:  resb W * H              ; this generation: 1 = alive
next:   resb W * H              ; the one being computed
line:   resb W * 2 + 1
gen:    resq 1

section .text
global _start

; alive(x, y) -> rax = 1 if (x, y) is on the board and alive
proc alive, x, y
    mov rax, [x]
    mov rcx, [y]
    .if rax u>= W || rcx u>= H      ; (unsigned: -1 is huge, so also outside)
        return 0
    .endif
    imul rcx, rcx, W
    add rcx, rax
    movzx eax, byte [cells + rcx]
endproc

; neighbours(x, y) -> rax = live cells among the 8 around (x, y)
proc neighbours, x, y
    uses rbx, r12, r13
    xor ebx, ebx                    ; the count
    mov r12, -1                     ; dy
    .while r12 <= 1
        mov r13, -1                 ; dx
        .while r13 <= 1
            .if r12 != 0 || r13 != 0
                mov rax, [x]
                add rax, r13
                mov rcx, [y]
                add rcx, r12
                invoke alive, rax, rcx
                add rbx, rax
            .endif
            inc r13
        .endw
        inc r12
    .endw
    return rbx
endproc

; step() - compute the next generation
proc step
    uses rbx, r12, r13
    xor r12d, r12d                  ; y
    .while r12 < H
        xor ebx, ebx                ; x
        .while rbx < W
            invoke neighbours, rbx, r12
            imul r13, r12, W
            add r13, rbx            ; index
            mov cl, 0
            .if rax == 3
                mov cl, 1                       ; born, or survives
            .elseif rax == 2 && byte [cells + r13] == 1
                mov cl, 1                       ; survives
            .endif
            mov [next + r13], cl
            inc rbx
        .endw
        inc r12
    .endw
    mem_copy cells, next, W * H
    inc qword [gen]
endproc

proc population
    xor eax, eax
    xor ecx, ecx
    .while rcx < W * H
        movzx edx, byte [cells + rcx]
        add rax, rdx
        inc rcx
    .endw
endproc

; set(x, y) - make a cell alive
proc set, x, y
    mov rax, [y]
    imul rax, rax, W
    add rax, [x]
    mov byte [cells + rax], 1
endproc

; start_pattern() - a glider, a blinker and an R-pentomino
proc start_pattern
    mem_set cells, 0, W * H
    invoke set, 2, 1                ; glider
    invoke set, 3, 2
    invoke set, 1, 3
    invoke set, 2, 3
    invoke set, 3, 3
    invoke set, 30, 4               ; blinker
    invoke set, 31, 4
    invoke set, 32, 4
    invoke set, 20, 11              ; R-pentomino
    invoke set, 21, 11
    invoke set, 19, 12
    invoke set, 20, 12
    invoke set, 20, 13
    mov qword [gen], 0
endproc

proc randomize
    uses rbx
    xor ebx, ebx
    .while rbx < W * H
        rand_range 4
        .if rax == 0                ; a quarter of the cells alive
            mov byte [cells + rbx], 1
        .else
            mov byte [cells + rbx], 0
        .endif
        inc rbx
    .endw
    mov qword [gen], 0
endproc

; print_board(live, dead) - one text line per row
proc print_board, live, dead
    uses rbx, r12
    xor r12d, r12d
    .while r12 < H
        xor ebx, ebx
        .while rbx < W
            imul rax, r12, W
            add rax, rbx
            mov cl, [dead]
            .if byte [cells + rax] != 0
                mov cl, [live]
            .endif
            mov [line + rbx], cl
            inc rbx
        .endw
        mov byte [line + W], 10
        sys_write STDOUT, line, W + 1
        inc r12
    .endw
endproc

; key_waiting(ms) -> rax = 1 if a key arrives within ms milliseconds
proc key_waiting, ms
    local pfd
    mov dword [pfd], STDIN          ; struct pollfd { int fd; short events, revents }
    mov word [pfd + 4], POLLIN
    mov word [pfd + 6], 0
    lea rax, [pfd]
    sys_poll rax, 1, qword [ms]
    .if rax > 0
        return 1
    .endif
    return 0
endproc

proc watch
    uses rbx
    term_raw
    .if rax < 0
        fail "life: not a terminal (try --steps N)"
    .endif
    term_alt_screen
    term_hide_cursor
    term_clear
    xor ebx, ebx                    ; 1 = paused
    .while 1
        term_home
        term_fg GREEN
        invoke print_board, '#', ' '
        term_reset
        invoke population
        print "generation %d, %d alive   Space pause  n step  r random  q quit  ", qword [gen], rax
        term_clear_eol
        invoke key_waiting, 100     ; wait up to 100 ms for a key
        .if rax
            read_keycode
            .break rax == 'q' || rax == -1
            .if rax == ' '
                xor rbx, 1
            .elseif rax == 'n'
                invoke step
            .elseif rax == 'r'
                invoke randomize
            .endif
        .elseif rbx == 0
            invoke step
        .endif
    .endw
    term_cleanup
endproc

_start:
    args_init
    invoke start_pattern
    arg 1
    .if rax != 0
        str_eq rax, "--steps"
        .if rax == 0
            fail "usage: life [--steps N]"
        .endif
        arg 2
        .if rax == 0
            fail "usage: life [--steps N]"
        .endif
        parse_udec rax
        mov rbx, rax
        .while rbx > 0
            invoke step
            dec rbx
        .endw
        invoke population
        print "generation %d, %d alive\n", qword [gen], rax
        invoke print_board, '#', '.'
        sys_exit 0
    .endif
    rand_seed
    invoke watch
    sys_exit 0
