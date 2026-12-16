; window.asm - lesson 12, step 1: a window, an event loop, a frame loop
; A square follows the mouse; Esc or closing the window quits.

%include "proc.inc"
%include "sdl2.inc"

section .bss
window:   resq 1
renderer: resq 1
event:    resb SDL_EVENT_SIZE
rect:     resb SDL_Rect_size

section .text
global main

proc main
    invoke SDL_Init, SDL_INIT_VIDEO
    .if eax != 0
        fail "window: SDL could not start"
    .endif
    invoke SDL_CreateWindow, "Step 1", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 640, 480, SDL_WINDOW_SHOWN
    mov [window], rax
    invoke SDL_CreateRenderer, rax, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    .if rax == 0
        invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_SOFTWARE
    .endif
    mov [renderer], rax
    mov dword [rect + SDL_Rect.w], 40
    mov dword [rect + SDL_Rect.h], 40
    .while 1                                ; one pass = one frame
        .while 1                            ; 1. handle every waiting event
            invoke SDL_PollEvent, event
            .break eax == 0
            mov eax, [event + ev_type]
            .if eax == SDL_QUIT
                jmp .done
            .elseif eax == SDL_KEYDOWN
                .if dword [event + ev_key_sym] == SDLK_ESCAPE
                    jmp .done
                .endif
            .elseif eax == SDL_MOUSEMOTION
                mov eax, [event + ev_motion_x]
                sub eax, 20
                mov [rect + SDL_Rect.x], eax
                mov eax, [event + ev_motion_y]
                sub eax, 20
                mov [rect + SDL_Rect.y], eax
            .endif
        .endw
        ; 2. draw the whole picture
        invoke SDL_SetRenderDrawColor, qword [renderer], 20, 24, 34, 255
        invoke SDL_RenderClear, qword [renderer]
        invoke SDL_SetRenderDrawColor, qword [renderer], 240, 190, 40, 255
        invoke SDL_RenderFillRect, qword [renderer], rect
        ; 3. show it (waits for the screen's refresh with PRESENTVSYNC)
        invoke SDL_RenderPresent, qword [renderer]
    .endw
.done:
    invoke SDL_Quit
    return 0
endproc
