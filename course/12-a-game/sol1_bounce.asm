; sol1_bounce.asm - lesson 12, exercise 1: a bouncing ball with a beep
;   sol1_bounce               a window: the ball bounces off the edges and
;                             beeps (higher for the side walls)
;   sol1_bounce --test STEPS  no window: count the bounces
; The rules are kept apart from SDL, so they can be tested without a screen.

%include "proc.inc"
%include "game.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

%define W 640
%define H 480
%define SIZE 20

section .data
bx_:    dq 100                  ; ball position and velocity (pixels, per step)
by_:    dq 50
vx:     dq 5
vy:     dq 3

section .bss
window:   resq 1
renderer: resq 1
event:    resb SDL_EVENT_SIZE
rect:     resb SDL_Rect_size
walls:    resq 1                ; side-wall bounces
floors:   resq 1                ; top/bottom bounces

section .text
global main

; move() -> rax = 0, 1 (side wall) or 2 (top or bottom)
proc move
    xor ecx, ecx
    mov rax, [bx_]
    add rax, [vx]
    .if rax < 0 || rax > W - SIZE
        neg qword [vx]
        inc qword [walls]
        mov ecx, 1
        mov rax, [bx_]
    .endif
    mov [bx_], rax
    mov rax, [by_]
    add rax, [vy]
    .if rax < 0 || rax > H - SIZE
        neg qword [vy]
        inc qword [floors]
        mov ecx, 2
        mov rax, [by_]
    .endif
    mov [by_], rax
    return rcx
endproc

proc play
    invoke SDL_Init, SDL_INIT_VIDEO
    invoke SDL_CreateWindow, "Bounce", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, W, H, SDL_WINDOW_SHOWN
    mov [window], rax
    invoke SDL_CreateRenderer, rax, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    .if rax == 0
        invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_SOFTWARE
    .endif
    mov [renderer], rax
    sound_init
    .while 1
        .while 1
            invoke SDL_PollEvent, event
            .break eax == 0
            .if dword [event + ev_type] == SDL_QUIT
                jmp .done
            .endif
        .endw
        invoke move
        .if rax == 1
            sound_tone 880, 30, 30
        .elseif rax == 2
            sound_tone 440, 30, 30
        .endif
        invoke SDL_SetRenderDrawColor, qword [renderer], 20, 24, 34, 255
        invoke SDL_RenderClear, qword [renderer]
        invoke SDL_SetRenderDrawColor, qword [renderer], 255, 255, 255, 255
        mov eax, dword [bx_]                ; SDL_Rect.x is a 4-byte int
        mov [rect + SDL_Rect.x], eax
        mov eax, dword [by_]
        mov [rect + SDL_Rect.y], eax
        mov dword [rect + SDL_Rect.w], SIZE
        mov dword [rect + SDL_Rect.h], SIZE
        invoke SDL_RenderFillRect, qword [renderer], rect
        invoke SDL_RenderPresent, qword [renderer]
        invoke SDL_Delay, 10            ; (a simple pace; catch.asm does better)
    .endw
.done:
    invoke SDL_Quit
endproc

proc main
    uses rbx
    args_init_main
    arg 1
    .if rax != 0
        str_eq rax, "--test"
        .if rax
            arg 2
            parse_udec rax
            mov rbx, rax
            .while rbx > 0
                invoke move
                dec rbx
            .endw
            print "side walls %d, top/bottom %d, ball at %d,%d\n", qword [walls], qword [floors], qword [bx_], qword [by_]
            return 0
        .endif
    .endif
    invoke play
    return 0
endproc
