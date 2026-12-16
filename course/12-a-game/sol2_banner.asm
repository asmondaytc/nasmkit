; sol2_banner.asm - lesson 12, exercise 2: a banner in a box
; Draws centred, multi-line text inside a border into banner.bmp (no window
; needed) and reports how big the text is.

%include "proc.inc"
%include "game.inc"
%include "fmt.inc"

%define W 480
%define H 200
%define SCALE 3

section .bss
surface:  resq 1
renderer: resq 1
rect:     resb SDL_Rect_size

section .text
global main

; frame(x, y, w, h, thickness) - a hollow rectangle from four bars
proc frame, x, y, w, h, t
    mov eax, [x]
    mov [rect + SDL_Rect.x], eax
    mov eax, [y]
    mov [rect + SDL_Rect.y], eax
    mov eax, [w]
    mov [rect + SDL_Rect.w], eax
    mov eax, [t]
    mov [rect + SDL_Rect.h], eax
    invoke SDL_RenderFillRect, qword [renderer], rect       ; top
    mov eax, [y]
    add eax, [h]
    sub eax, [t]
    mov [rect + SDL_Rect.y], eax
    invoke SDL_RenderFillRect, qword [renderer], rect       ; bottom
    mov eax, [y]
    mov [rect + SDL_Rect.y], eax
    mov eax, [t]
    mov [rect + SDL_Rect.w], eax
    mov eax, [h]
    mov [rect + SDL_Rect.h], eax
    invoke SDL_RenderFillRect, qword [renderer], rect       ; left
    mov eax, [x]
    add eax, [w]
    sub eax, [t]
    mov [rect + SDL_Rect.x], eax
    invoke SDL_RenderFillRect, qword [renderer], rect       ; right
endproc

proc main
    uses rbx
    invoke SDL_Init, 0
    invoke SDL_CreateRGBSurfaceWithFormat, 0, W, H, 32, SDL_PIXELFORMAT_RGB888
    mov [surface], rax
    invoke SDL_CreateSoftwareRenderer, rax
    mov [renderer], rax
    invoke SDL_SetRenderDrawColor, qword [renderer], 18, 20, 30, 255
    invoke SDL_RenderClear, qword [renderer]
    invoke SDL_SetRenderDrawColor, qword [renderer], 143, 212, 0, 255
    invoke frame, 10, 10, W - 20, H - 20, 4
    ; three lines: 9 * SCALE pixels per line, so the block is 27 * 3 tall
    text_width `nasmkit\nlearn assembly\nby building things`, SCALE
    mov rbx, rax
    print "text: %d x %d pixels\n", rbx, 3 * 9 * SCALE - 2 * SCALE
    invoke SDL_SetRenderDrawColor, qword [renderer], 240, 245, 235, 255
    text_center qword [renderer], W / 2, (H - (3 * 9 - 2) * SCALE) / 2, SCALE, `nasmkit\nlearn assembly\nby building things`
    invoke SDL_RenderPresent, qword [renderer]
    invoke SDL_RWFromFile, "build/banner.bmp", "wb"
    invoke SDL_SaveBMP_RW, qword [surface], rax, 1
    .if eax == 0
        print "saved build/banner.bmp\n"
    .endif
    return 0
endproc
