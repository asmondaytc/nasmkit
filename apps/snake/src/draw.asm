; draw.asm - one frame of the snake game with SDL2 rectangles
;   board: two-tone checkerboard; snake: bright head, body fading towards
;   the tail, eyes looking ahead; food: red with a highlight; paused or
;   over: the board is dimmed.

%include "proc.inc"
%include "sdl2.inc"
%include "snake.inc"

section .bss
ren:    resq 1                      ; the renderer of this frame
rect:   resb SDL_Rect_size

section .text

; color(r, g, b, a)
proc color, r, g, b, a
    invoke SDL_SetRenderDrawColor, qword [ren], qword [r], qword [g], qword [b], qword [a]
endproc

; box(x, y, w, h) - filled rectangle in pixels
proc box, x, y, w, h
    mov eax, [x]
    mov [rect + SDL_Rect.x], eax
    mov eax, [y]
    mov [rect + SDL_Rect.y], eax
    mov eax, [w]
    mov [rect + SDL_Rect.w], eax
    mov eax, [h]
    mov [rect + SDL_Rect.h], eax
    invoke SDL_RenderFillRect, qword [ren], rect
endproc

; cell(col, row, inset) - a grid cell, shrunk by inset pixels on each side
proc cell, col, row, inset
    mov rax, [col]
    imul rax, rax, CELL
    add rax, [inset]
    mov rdx, [row]
    imul rdx, rdx, CELL
    add rdx, [inset]
    mov rcx, CELL
    sub rcx, [inset]
    sub rcx, [inset]
    invoke box, rax, rdx, rcx, rcx
endproc

; draw_frame(renderer)
proc draw_frame, renderer
    uses rbx, r12, r13, r14, r15
    mov rax, [renderer]
    mov [ren], rax
    invoke SDL_SetRenderDrawBlendMode, qword [ren], SDL_BLENDMODE_BLEND

    ; board
    invoke color, 22, 26, 34, 255
    invoke SDL_RenderClear, qword [ren]
    invoke color, 27, 32, 42, 255
    xor r12d, r12d                      ; y
    .while r12 < GRID_H
        xor ebx, ebx                    ; x
        .while rbx < GRID_W
            mov rax, rbx
            add rax, r12
            test al, 1
            .if !zero
                invoke cell, rbx, r12, 0
            .endif
            inc rbx
        .endw
        inc r12
    .endw

    ; food
    invoke color, 232, 72, 60, 255
    invoke cell, qword [food_x], qword [food_y], 4
    invoke color, 255, 170, 150, 255
    mov rax, [food_x]
    imul rax, rax, CELL
    add rax, 7
    mov rdx, [food_y]
    imul rdx, rdx, CELL
    add rdx, 7
    invoke box, rax, rdx, 4, 4

    ; snake, tail first so the head is drawn on top
    mov r12, [len]
    .while r12 > 0
        dec r12                         ; segment index (0 = head)
        invoke game_segment, r12
        mov r13, rax                    ; x
        mov r14, rdx                    ; y
        .if r12 == 0
            invoke color, 150, 235, 100, 255
        .else
            mov rax, 215                ; green fades along the body
            sub rax, r12
            sub rax, r12
            .if rax < 120
                mov rax, 120
            .endif
            invoke color, 70, rax, 90, 255
        .endif
        invoke cell, r13, r14, 2
    .endw

    ; eyes: two dark squares on the side the head is moving towards
    invoke game_segment, 0
    imul r13, rax, CELL                 ; head pixel x, y
    imul r14, rdx, CELL
    invoke color, 20, 30, 20, 255
    mov rax, [dir]
    .if rax == DIR_UP
        lea rbx, [r13 + 5]
        lea r12, [r14 + 5]
        lea r15, [r13 + CELL - 9]
        invoke box, rbx, r12, 4, 4
        invoke box, r15, r12, 4, 4
    .elseif rax == DIR_DOWN
        lea rbx, [r13 + 5]
        lea r12, [r14 + CELL - 9]
        lea r15, [r13 + CELL - 9]
        invoke box, rbx, r12, 4, 4
        invoke box, r15, r12, 4, 4
    .elseif rax == DIR_LEFT
        lea rbx, [r13 + 5]
        lea r12, [r14 + 5]
        lea r15, [r14 + CELL - 9]
        invoke box, rbx, r12, 4, 4
        invoke box, rbx, r15, 4, 4
    .else
        lea rbx, [r13 + CELL - 9]
        lea r12, [r14 + 5]
        lea r15, [r14 + CELL - 9]
        invoke box, rbx, r12, 4, 4
        invoke box, rbx, r15, 4, 4
    .endif

    ; paused or over: dim everything
    .if qword [state] != ST_PLAY
        .if qword [state] == ST_OVER
            invoke color, 60, 0, 0, 120
        .else
            invoke color, 0, 0, 0, 140
        .endif
        invoke box, 0, 0, WIN_W, WIN_H
    .endif
endproc
