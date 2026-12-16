; sdl_demo.asm - SDL2 window with a bouncing square. Esc or close quits.

%include "sdl2.inc"

%define WIN_W 640
%define WIN_H 480
%define SIZE  48

section .rodata
cstr win_title, "nasmkit + SDL2"
cstr err_fmt,   "SDL error: %s", 10
extern printf

section .data
box:  istruc SDL_Rect
        at SDL_Rect.x, dd 40
        at SDL_Rect.y, dd 60
        at SDL_Rect.w, dd SIZE
        at SDL_Rect.h, dd SIZE
      iend
dx_:  dd 4
dy_:  dd 3

section .bss
event:  resb SDL_EVENT_SIZE

section .text
global main

cfunc main
    ccall SDL_Init, SDL_INIT_VIDEO
    test eax, eax
    jnz .fail

    ccall SDL_CreateWindow, win_title, SDL_WINDOWPOS_CENTERED, \
          SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN
    test rax, rax
    jz .fail
    mov r12, rax                                    ; r12 = window

    ccall SDL_CreateRenderer, r12, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    test rax, rax
    jz .fail
    mov r13, rax                                    ; r13 = renderer

.frame:
    ; --- events ---
.poll:
    ccall SDL_PollEvent, event
    test eax, eax
    jz .update
    mov eax, [event + ev_type]
    cmp eax, SDL_QUIT
    je .quit
    cmp eax, SDL_KEYDOWN
    jne .poll
    cmp dword [event + ev_key_sym], SDLK_ESCAPE
    je .quit
    jmp .poll

    ; --- move & bounce ---
.update:
    mov eax, [box + SDL_Rect.x]
    add eax, [dx_]
    mov [box + SDL_Rect.x], eax
    cmp eax, 0
    jle .flip_x
    cmp eax, WIN_W - SIZE
    jl .y
.flip_x:
    neg dword [dx_]
.y:
    mov eax, [box + SDL_Rect.y]
    add eax, [dy_]
    mov [box + SDL_Rect.y], eax
    cmp eax, 0
    jle .flip_y
    cmp eax, WIN_H - SIZE
    jl .draw
.flip_y:
    neg dword [dy_]

    ; --- draw ---
.draw:
    ccall SDL_SetRenderDrawColor, r13, 20, 24, 40, 255
    ccall SDL_RenderClear, r13
    ccall SDL_SetRenderDrawColor, r13, 250, 190, 40, 255
    ccall SDL_RenderFillRect, r13, box
    ccall SDL_RenderPresent, r13
    ccall SDL_Delay, 16
    jmp .frame

.quit:
    ccall SDL_DestroyRenderer, r13
    ccall SDL_DestroyWindow, r12
    ccall SDL_Quit
    xor eax, eax
    jmp .ret

.fail:
    ccall SDL_GetError
    ccall printf, err_fmt, rax
    ccall SDL_Quit
    mov eax, 1
.ret:
cret
