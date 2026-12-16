; {{NAME}}.asm - SDL2 window with a frame loop

%include "sdl2.inc"

%define WIN_W 800
%define WIN_H 600

section .rodata
cstr win_title, "{{NAME}}"

section .bss
event: resb SDL_EVENT_SIZE

section .text
global main

cfunc main
    ccall SDL_Init, SDL_INIT_VIDEO
    ccall SDL_CreateWindow, win_title, SDL_WINDOWPOS_CENTERED, \
          SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN
    mov r12, rax                                ; r12 = window
    ccall SDL_CreateRenderer, r12, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    mov r13, rax                                ; r13 = renderer

.frame:
    ccall SDL_PollEvent, event
    test eax, eax
    jz .draw
    cmp dword [event + ev_type], SDL_QUIT
    je .quit
    cmp dword [event + ev_type], SDL_KEYDOWN
    jne .frame
    cmp dword [event + ev_key_sym], SDLK_ESCAPE
    je .quit
    jmp .frame

.draw:
    ccall SDL_SetRenderDrawColor, r13, 30, 30, 46, 255
    ccall SDL_RenderClear, r13
    ; draw here
    ccall SDL_RenderPresent, r13
    ccall SDL_Delay, 16
    jmp .frame

.quit:
    ccall SDL_DestroyRenderer, r13
    ccall SDL_DestroyWindow, r12
    ccall SDL_Quit
    xor eax, eax
cret
