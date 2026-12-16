; draw.asm - one frame of breakout with SDL2 rectangles
;   bricks (a colour per row), paddle, ball, and the score, level and lives
;   at the top (text from game.inc)

%include "proc.inc"
%include "sdl2.inc"
%include "breakout.inc"
%include "game.inc"
%include "fmt.inc"

section .rodata
; row colours: r, g, b (bytes)
row_rgb: db 230,72,72,  240,140,60,  240,200,70,  110,210,90,  80,160,240,  170,110,230

section .bss
ren:   resq 1
rect:  resb SDL_Rect_size
line:  resb 64

section .text

proc color, r, g, b, a
    invoke SDL_SetRenderDrawColor, qword [ren], qword [r], qword [g], qword [b], qword [a]
endproc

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

proc draw_frame, renderer
    uses rbx, r12, r13, r14
    mov rax, [renderer]
    mov [ren], rax
    invoke SDL_SetRenderDrawBlendMode, qword [ren], SDL_BLENDMODE_BLEND
    invoke color, 16, 18, 28, 255
    invoke SDL_RenderClear, qword [ren]

    ; top bar: score (left), level (middle), lives (right)
    invoke color, 230, 230, 240, 255
    sprint line, 64, "SCORE %d", qword [score]
    text_draw qword [ren], 18, 20, 3, line
    invoke color, 120, 130, 160, 255
    sprint line, 64, "LEVEL %d", qword [level]
    text_center qword [ren], WIN_W / 2, 20, 3, line
    mov rbx, [lives]
    mov r12, WIN_W - 30
    .while rbx > 0
        invoke color, 230, 230, 240, 255
        invoke box, r12, 22, 14, 14
        sub r12, 24
        dec rbx
    .endw

    ; bricks
    xor ebx, ebx                        ; row
    .while rbx < ROWS
        imul rax, rbx, 3
        movzx r8d, byte [row_rgb + rax]
        movzx r9d, byte [row_rgb + rax + 1]
        movzx r10d, byte [row_rgb + rax + 2]
        invoke color, r8, r9, r10, 255
        xor r12d, r12d                  ; column
        .while r12 < COLS
            imul rax, rbx, COLS
            add rax, r12
            .if byte [bricks + rax] != 0
                imul r13, r12, BRICK_W + GAP
                add r13, BRICKS_X
                imul r14, rbx, BRICK_H + GAP
                add r14, BRICKS_Y
                invoke box, r13, r14, BRICK_W, BRICK_H
            .endif
            inc r12
        .endw
        inc rbx
    .endw

    ; paddle and ball
    invoke color, 200, 210, 230, 255
    movsd xmm0, [paddle_x]
    cvttsd2si rax, xmm0
    sub rax, PADDLE_W / 2
    invoke box, rax, PADDLE_Y, PADDLE_W, PADDLE_H
    invoke color, 255, 255, 255, 255
    movsd xmm0, [ball_x]
    cvttsd2si rax, xmm0
    sub rax, BALL_R
    movsd xmm0, [ball_y]
    cvttsd2si rdx, xmm0
    sub rdx, BALL_R
    invoke box, rax, rdx, 2 * BALL_R, 2 * BALL_R

    ; paused or over: dim
    .if qword [state] == ST_PAUSE || qword [state] == ST_OVER
        invoke color, 0, 0, 0, 150
        invoke box, 0, 0, WIN_W, WIN_H
    .endif
endproc
