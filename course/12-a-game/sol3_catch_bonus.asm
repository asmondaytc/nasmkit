; sol3_catch_bonus.asm - lesson 12, exercise 3: catch.asm with two extras
;   * one block in 8 is golden: it is worth 5 points
;   * every 25 points give an extra life (at most 5)
; Changes from catch.asm are marked "; bonus".
;   catch                          play: mouse or arrows/A/D move the paddle
;   catch --test SEED STEPS        the autopilot plays without a window
;   catch --shot FILE SEED STEPS   the same, then one frame into FILE (BMP)
; Blocks fall faster as the score grows; a block that reaches the bottom
; costs a life; three lost lives end the game.

%include "proc.inc"
%include "game.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "random.inc"
%include "time.inc"
%include "debug.inc"

%define W           640
%define H           480
%define BLOCK       24              ; block size (pixels)
%define MAX_BLOCKS  8
%define PADDLE_W    90
%define PADDLE_H    12
%define PADDLE_Y    440
%define PADDLE_SPEED 7              ; pixels per step
%define STEPS_PER_S 120
%define NS_PER_STEP (1000000000 / STEPS_PER_S)

%define ST_TITLE    0
%define ST_PLAY     1
%define ST_OVER     2

section .data
fall0:      dq 1.5                  ; starting fall speed, pixels per step
fall_up:    dq 0.08                 ; added for every block caught
fall_max:   dq 6.0
top:        dq -24.0                ; where a new block starts (-BLOCK)

section .bss
block_x:    resq MAX_BLOCKS         ; left edge, pixels
block_y:    resq MAX_BLOCKS         ; top edge, pixels (double)
block_on:   resq MAX_BLOCKS         ; 1 = falling
block_rgb:  resq MAX_BLOCKS         ; colour number 0..3, 4 = gold   ; bonus
next_life:  resq 1                  ; score that earns the next life ; bonus
paddle_x:   resq 1                  ; centre, pixels
fall:       resq 1                  ; double: current fall speed
spawn_timer: resq 1
score:      resq 1
lives:      resq 1
missed:     resq 1
state:      resq 1
auto_on:    resq 1                  ; 1 = the autopilot steers
window:     resq 1
renderer:   resq 1
event:      resb SDL_EVENT_SIZE
text:       resb 64

section .rodata
palette:    db 240,190,40,  90,200,250,  250,110,90,  150,220,90
            db 255,215,0                                        ; bonus: gold

section .text
global main

; ---- the rules (no SDL here) ----------------------------------------------------
proc new_game
    mem_set block_on, 0, MAX_BLOCKS * 8
    mov qword [paddle_x], W / 2
    movsd xmm0, [fall0]
    movsd [fall], xmm0
    mov qword [spawn_timer], 0
    mov qword [score], 0
    mov qword [missed], 0
    mov qword [lives], 3
    mov qword [next_life], 25           ; bonus
    mov qword [state], ST_PLAY
endproc

; spawn() - start a block in a free slot, at a random x
proc spawn
    uses rbx
    xor ebx, ebx
    .while rbx < MAX_BLOCKS
        .if qword [block_on + rbx*8] == 0
            rand_range W - BLOCK
            mov [block_x + rbx*8], rax
            movsd xmm0, [top]
            movsd [block_y + rbx*8], xmm0
            rand_range 4
            mov [block_rgb + rbx*8], rax
            rand_range 8                        ; bonus: 1 in 8 is gold
            .if rax == 0
                mov qword [block_rgb + rbx*8], 4
            .endif
            mov qword [block_on + rbx*8], 1
            return 0
        .endif
        inc rbx
    .endw
endproc

; move_paddle(dx) - with the paddle kept inside the window
proc move_paddle, dx_
    mov rax, [paddle_x]
    add rax, [dx_]
    .if rax < PADDLE_W / 2
        mov rax, PADDLE_W / 2
    .elseif rax > W - PADDLE_W / 2
        mov rax, W - PADDLE_W / 2
    .endif
    mov [paddle_x], rax
endproc

; step() -> rax: 0 nothing, 1 a block caught, 2 a block missed
proc step
    uses rbx, r12
    local result
    mov qword [result], 0
    .if qword [state] != ST_PLAY
        return 0
    .endif
    ; a new block every so often: sooner as the score grows
    inc qword [spawn_timer]
    mov rax, 70
    sub rax, [score]
    .if rax < 22
        mov rax, 22
    .endif
    .if qword [spawn_timer] >= rax
        mov qword [spawn_timer], 0
        invoke spawn
    .endif
    xor ebx, ebx
    .while rbx < MAX_BLOCKS
        .if qword [block_on + rbx*8] != 0
            movsd xmm0, [block_y + rbx*8]       ; fall
            addsd xmm0, [fall]
            movsd [block_y + rbx*8], xmm0
            cvttsd2si r12, xmm0                 ; top edge as an integer
            ; caught: the block's bottom reaches the paddle, and they overlap
            mov rax, [paddle_x]
            sub rax, PADDLE_W / 2               ; paddle left
            mov rcx, [block_x + rbx*8]
            lea rdx, [r12 + BLOCK]
            .if rdx >= PADDLE_Y && r12 <= PADDLE_Y + PADDLE_H
                lea r8, [rcx + BLOCK]
                lea r9, [rax + PADDLE_W]
                .if r8 > rax && rcx < r9
                    mov qword [block_on + rbx*8], 0
                    mov rax, 1
                    .if qword [block_rgb + rbx*8] == 4  ; bonus: gold counts 5
                        mov rax, 5
                    .endif
                    add [score], rax
                    mov rax, [score]                    ; bonus: extra lives
                    .while rax >= [next_life]
                        add qword [next_life], 25
                        .if qword [lives] < 5
                            inc qword [lives]
                        .endif
                    .endw
                    movsd xmm0, [fall]          ; faster, up to a limit
                    addsd xmm0, [fall_up]
                    .if xmm0 f> qword [fall_max]
                        movsd xmm0, [fall_max]
                    .endif
                    movsd [fall], xmm0
                    mov qword [result], 1
                .endif
            .endif
            .if r12 > H                         ; reached the bottom
                mov qword [block_on + rbx*8], 0
                inc qword [missed]
                dec qword [lives]
                mov qword [result], 2
                .if qword [lives] == 0
                    mov qword [state], ST_OVER
                .endif
            .endif
        .endif
        inc rbx
    .endw
    return [result]
endproc

; autopilot() - steer towards the lowest falling block
proc autopilot
    uses rbx
    mov rcx, -1                         ; best block
    mov r8, -1000000                    ; its y
    xor ebx, ebx
    .while rbx < MAX_BLOCKS
        .if qword [block_on + rbx*8] != 0
            movsd xmm0, [block_y + rbx*8]
            cvttsd2si rax, xmm0
            .if rax > r8
                mov r8, rax
                mov rcx, rbx
            .endif
        .endif
        inc rbx
    .endw
    .if rcx < 0
        return 0
    .endif
    mov rax, [block_x + rcx*8]
    add rax, BLOCK / 2
    sub rax, [paddle_x]                 ; distance to go
    .if rax > PADDLE_SPEED
        mov rax, PADDLE_SPEED
    .elseif rax < -PADDLE_SPEED
        mov rax, -PADDLE_SPEED
    .endif
    invoke move_paddle, rax
endproc

; ---- the picture ----------------------------------------------------------------
proc ink, r, g, b, a
    invoke SDL_SetRenderDrawColor, qword [renderer], qword [r], qword [g], qword [b], qword [a]
endproc

proc box, x, y, w, h
    local rect:16
    mov eax, [x]
    mov [rect], eax
    mov eax, [y]
    mov [rect + 4], eax
    mov eax, [w]
    mov [rect + 8], eax
    mov eax, [h]
    mov [rect + 12], eax
    lea rax, [rect]
    invoke SDL_RenderFillRect, qword [renderer], rax
endproc

proc draw
    uses rbx, r12
    invoke ink, 18, 20, 30, 255
    invoke SDL_RenderClear, qword [renderer]
    ; blocks
    xor ebx, ebx
    .while rbx < MAX_BLOCKS
        .if qword [block_on + rbx*8] != 0
            imul rax, qword [block_rgb + rbx*8], 3
            movzx r8d, byte [palette + rax]
            movzx r9d, byte [palette + rax + 1]
            movzx r10d, byte [palette + rax + 2]
            invoke ink, r8, r9, r10, 255
            movsd xmm0, [block_y + rbx*8]
            cvttsd2si r12, xmm0
            invoke box, qword [block_x + rbx*8], r12, BLOCK, BLOCK
        .endif
        inc rbx
    .endw
    ; paddle
    invoke ink, 220, 225, 240, 255
    mov rax, [paddle_x]
    sub rax, PADDLE_W / 2
    invoke box, rax, PADDLE_Y, PADDLE_W, PADDLE_H
    ; score and lives
    invoke ink, 230, 230, 240, 255
    sprint text, 64, "SCORE %d", qword [score]
    text_draw qword [renderer], 12, 10, 3, text
    sprint text, 64, "LIVES %d", qword [lives]
    text_width text, 3
    mov rcx, W - 12
    sub rcx, rax
    text_draw qword [renderer], rcx, 10, 3, text
    ; title and game over
    .if qword [state] == ST_TITLE
        invoke ink, 18, 20, 30, 230
        invoke SDL_RenderFillRect, qword [renderer], 0
        invoke ink, 240, 190, 40, 255
        text_center qword [renderer], W / 2, 120, 9, "CATCH!"
        invoke ink, 230, 230, 240, 255
        text_center qword [renderer], W / 2, 250, 3, "press SPACE to play"
        invoke ink, 130, 140, 170, 255
        text_center qword [renderer], W / 2, 300, 2, `mouse or arrows move the paddle\nO autopilot    Esc quit`
    .elseif qword [state] == ST_OVER
        invoke ink, 0, 0, 0, 150
        invoke SDL_RenderFillRect, qword [renderer], 0
        invoke ink, 255, 90, 70, 255
        text_center qword [renderer], W / 2, 170, 7, "GAME OVER"
        invoke ink, 230, 230, 240, 255
        sprint text, 64, "%d points", qword [score]
        text_center qword [renderer], W / 2, 250, 3, text
        invoke ink, 130, 140, 170, 255
        text_center qword [renderer], W / 2, 300, 2, "SPACE to play again"
    .endif
endproc

; ---- test modes -------------------------------------------------------------------
proc auto_run, seed, steps
    uses rbx
    rand_seed qword [seed]
    invoke new_game
    xor ebx, ebx
    .while rbx u< [steps]
        .break qword [state] == ST_OVER
        invoke autopilot
        invoke step
        inc rbx
    .endw
    return rbx
endproc

proc run_shot, file, seed, steps
    uses rbx
    invoke SDL_Init, 0
    invoke auto_run, qword [seed], qword [steps]
    invoke SDL_CreateRGBSurfaceWithFormat, 0, W, H, 32, SDL_PIXELFORMAT_RGB888
    mov rbx, rax
    invoke SDL_CreateSoftwareRenderer, rbx
    mov [renderer], rax
    invoke draw
    invoke SDL_RenderPresent, qword [renderer]
    invoke SDL_RWFromFile, qword [file], "wb"
    invoke SDL_SaveBMP_RW, rbx, rax, 1
    print "saved %s (score %d)\n", qword [file], qword [score]
    return 0
endproc

; ---- playing ------------------------------------------------------------------------
proc play
    uses rbx, r12, r13
    local keys
    invoke SDL_Init, SDL_INIT_VIDEO
    .if eax != 0
        fail "catch: no video"
    .endif
    invoke SDL_CreateWindow, "Catch! (bonus)", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, W, H, SDL_WINDOW_SHOWN
    mov [window], rax
    invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    .if rax == 0
        invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_SOFTWARE
    .endif
    mov [renderer], rax
    sound_init
    rand_seed
    mov qword [state], ST_TITLE
    mov qword [paddle_x], W / 2
    mov qword [lives], 3
    time_mono
    mov r12, rax                        ; time of the last step
    .while 1
        ; events
        .while 1
            invoke SDL_PollEvent, event
            .break eax == 0
            mov eax, [event + ev_type]
            .if eax == SDL_QUIT
                jmp .quit
            .elseif eax == SDL_MOUSEMOTION
                mov eax, [event + ev_motion_x]
                sub rax, [paddle_x]
                invoke move_paddle, rax
            .elseif eax == SDL_KEYDOWN
                mov eax, [event + ev_key_sym]
                .if eax == SDLK_ESCAPE
                    jmp .quit
                .elseif eax == 'o'
                    xor qword [auto_on], 1
                .elseif eax == SDLK_SPACE && qword [state] != ST_PLAY
                    invoke new_game
                    sound_slide 300, 900, 120, 40
                .endif
            .endif
        .endw
        ; fixed steps: the game runs at the same speed on any computer
        time_mono
        mov r13, rax
        xor ebx, ebx
        .while 1
            mov rax, r13
            sub rax, r12
            .break rax < NS_PER_STEP
            .if rbx == 10                   ; far behind: skip ahead
                mov r12, r13
                .break
            .endif
            .if qword [auto_on]
                invoke autopilot
            .else
                invoke SDL_GetKeyboardState, 0  ; one byte per key: 1 = held
                mov [keys], rax                 ; (move_paddle changes rax)
                .if byte [rax + 80] != 0 || byte [rax + 4] != 0     ; left, A
                    invoke move_paddle, -PADDLE_SPEED
                .endif
                mov rax, [keys]
                .if byte [rax + 79] != 0 || byte [rax + 7] != 0     ; right, D
                    invoke move_paddle, PADDLE_SPEED
                .endif
            .endif
            invoke step
            .if rax == 1
                sound_tone 660, 40, 35          ; caught
            .elseif rax == 2
                .if qword [state] == ST_OVER
                    sound_noise 250, 60         ; game over
                    sound_slide_then 300, 60, 500, 40
                .else
                    sound_slide 400, 120, 250, 40   ; missed
                .endif
            .endif
            add r12, NS_PER_STEP
            inc rbx
        .endw
        invoke draw
        invoke SDL_RenderPresent, qword [renderer]
        invoke SDL_Delay, 1
    .endw
.quit:
    invoke SDL_Quit
endproc

proc num_arg, i
    arg qword [i]
    .if rax != 0
        parse_udec rax
    .endif
endproc

proc main
    uses rbx, r12, r13
    args_init_main
    crash_report
    arg 1
    mov rbx, rax
    .if rbx != 0
        str_eq rbx, "--test"
        .if rax
            invoke num_arg, 2
            mov r12, rax
            invoke num_arg, 3
            invoke auto_run, r12, rax
            print "steps %d  points %d  missed %d  lives %d\n", rax, qword [score], qword [missed], qword [lives]
            return 0
        .endif
        str_eq rbx, "--shot"
        .if rax
            invoke num_arg, 3
            mov r12, rax
            invoke num_arg, 4
            mov r13, rax
            arg 2
            invoke run_shot, rax, r12, r13
            return 0
        .endif
        fail "usage: catch | catch --test SEED STEPS | catch --shot FILE SEED STEPS"
    .endif
    invoke play
    return 0
endproc
