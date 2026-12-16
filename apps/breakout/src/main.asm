; main.asm - breakout: window, input, timing; and test modes
;
;   breakout                          play
;   breakout --test SEED STEPS        autopilot, no window: print the result
;   breakout --check SEED STEPS       the same, checking the physics after
;                                     every step (fails loudly on a problem)
;   breakout --idle SEED STEPS        the paddle never moves (tests losing
;                                     balls and the end of the game)
;   breakout --shot FILE SEED STEPS   autopilot, then one frame into FILE (BMP)
;   breakout --title-shot FILE        the title screen into FILE
;
; Keys: left/right or A/D (or the mouse) move the paddle, Space serves (and
; starts a new game when it is over), P pauses, O toggles the autopilot,
; Esc quits.

%include "proc.inc"
%include "sdl2.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "random.inc"
%include "time.inc"
%include "debug.inc"
%include "breakout.inc"
%include "game.inc"

%define SCAN_A      4               ; SDL scancodes for held keys
%define SCAN_D      7
%define SCAN_RIGHT  79
%define SCAN_LEFT   80
%define MAX_CATCH_UP 10

section .data
paddle_speed: dq 9.0
paddle_left:  dq -9.0

section .bss
window:    resq 1
renderer:  resq 1
event:     resb SDL_EVENT_SIZE
autopilot: resq 1
quit_now:  resq 1
idle:      resq 1
on_title:  resq 1
seen_paddle: resq 1                     ; event counters already played
seen_wall:   resq 1
seen_brick:  resq 1
seen_lives:  resq 1
seen_level:  resq 1
seen_state:  resq 1
msg:       resb 64
title:     resb 200
lasttitle: resb 200

section .text
global main

proc update_title
    uses rbx
    lea rbx, [hint_play]
    .if qword [state] == ST_SERVE
        lea rbx, [hint_serve]
    .elseif qword [state] == ST_PAUSE
        lea rbx, [hint_pause]
    .elseif qword [state] == ST_OVER
        lea rbx, [hint_over]
    .endif
    .if qword [autopilot] && qword [state] != ST_OVER
        lea rbx, [hint_auto]
    .endif
    sprint title, 200, "Breakout    score %d    level %d    lives %d%s", qword [score], qword [level], qword [lives], rbx
    str_eq title, lasttitle
    .if rax == 0
        invoke SDL_SetWindowTitle, qword [window], title
        str_copy lasttitle, title, 200
    .endif
endproc

proc handle_key, sym, repeat
    mov rax, [sym]
    .if rax == SDLK_ESCAPE
        mov qword [quit_now], 1
    .elseif qword [repeat] != 0
        return 0
    .elseif qword [on_title]
        .if rax == SDLK_SPACE || rax == SDLK_RETURN || rax == 'o'
            .if rax == 'o'
                mov qword [autopilot], 1
            .endif
            mov qword [on_title], 0
            invoke game_new
            invoke sync_events
            sound_slide 300, 900, 150, 40
        .endif
    .elseif rax == SDLK_SPACE
        .if qword [state] == ST_SERVE
            invoke game_launch
        .elseif qword [state] == ST_OVER
            invoke game_new
        .elseif qword [state] == ST_PAUSE
            mov qword [state], ST_PLAY
        .endif
    .elseif rax == 'p'
        .if qword [state] == ST_PLAY
            mov qword [state], ST_PAUSE
        .elseif qword [state] == ST_PAUSE
            mov qword [state], ST_PLAY
        .endif
    .elseif rax == 'o'
        xor qword [autopilot], 1
    .endif
endproc

; held keys move the paddle a little every step
proc keyboard_paddle
    uses rbx
    invoke SDL_GetKeyboardState, 0
    mov rbx, rax                        ; array indexed by scancode
    .if byte [rbx + SCAN_LEFT] != 0 || byte [rbx + SCAN_A] != 0
        invoke game_paddle_by, qword [paddle_left]
    .endif
    .if byte [rbx + SCAN_RIGHT] != 0 || byte [rbx + SCAN_D] != 0
        invoke game_paddle_by, qword [paddle_speed]
    .endif
endproc

; ---- messages and sound effects ----------------------------------------------------
proc ink, r, g, b, a
    invoke SDL_SetRenderDrawColor, qword [renderer], qword [r], qword [g], qword [b], qword [a]
endproc

proc draw_overlay
    .if qword [on_title]
        invoke ink, 16, 18, 28, 235
        invoke SDL_RenderFillRect, qword [renderer], 0
        invoke ink, 240, 200, 70, 255
        text_center qword [renderer], WIN_W / 2, 150, 11, "BREAKOUT"
        invoke ink, 230, 230, 240, 255
        text_center qword [renderer], WIN_W / 2, 300, 3, "press SPACE to play"
        invoke ink, 130, 140, 170, 255
        text_center qword [renderer], WIN_W / 2, 360, 2, `mouse, arrows or A/D move the paddle\nSPACE serves    P pause    O autopilot    Esc quit`
    .elseif qword [state] == ST_SERVE
        invoke ink, 230, 230, 240, 255
        sprint msg, 64, "LEVEL %d", qword [level]
        text_center qword [renderer], WIN_W / 2, 330, 6, msg
        invoke ink, 130, 140, 170, 255
        text_center qword [renderer], WIN_W / 2, 400, 2, "SPACE or click to serve"
    .elseif qword [state] == ST_PAUSE
        invoke ink, 230, 230, 240, 255
        text_center qword [renderer], WIN_W / 2, 300, 8, "PAUSED"
    .elseif qword [state] == ST_OVER
        invoke ink, 255, 90, 70, 255
        text_center qword [renderer], WIN_W / 2, 260, 8, "GAME OVER"
        invoke ink, 230, 230, 240, 255
        sprint msg, 64, "score %d", qword [score]
        text_center qword [renderer], WIN_W / 2, 350, 4, msg
        invoke ink, 130, 140, 170, 255
        text_center qword [renderer], WIN_W / 2, 410, 2, "SPACE for a new game    Esc to quit"
    .endif
endproc

; sync_events() - take the current counters as already heard
proc sync_events
    mov rax, [paddle_hits]
    mov [seen_paddle], rax
    mov rax, [wall_hits]
    mov [seen_wall], rax
    mov rax, [brick_hits]
    mov [seen_brick], rax
    mov rax, [lives]
    mov [seen_lives], rax
    mov rax, [level]
    mov [seen_level], rax
    mov rax, [state]
    mov [seen_state], rax
endproc

; sounds() - one effect for what happened since the last frame (the most
; important one wins: game over, lost ball, new level, brick, paddle, wall)
proc sounds
    mov rax, [state]
    mov rcx, [lives]
    mov rdx, [level]
    .if rax == ST_OVER && qword [seen_state] != ST_OVER
        sound_noise 300, 60
        sound_slide_then 400, 60, 600, 40
    .elseif rcx < [seen_lives]
        sound_slide 500, 90, 400, 45                ; the ball is lost
    .elseif rdx > [seen_level]
        sound_tone 523, 90, 40                      ; level cleared
        sound_tone_then 659, 90, 40
        sound_tone_then 784, 90, 40
        sound_tone_then 1047, 200, 40
    .else
        mov rax, [brick_hits]
        .if rax != [seen_brick]
            mov rcx, [brick_row]                    ; higher rows ring higher
            mov rax, 5
            sub rax, rcx
            imul rax, rax, 90
            add rax, 440
            sound_tone rax, 45, 35
        .else
            mov rax, [paddle_hits]
            .if rax != [seen_paddle]
                sound_tone 262, 40, 40
            .else
                mov rax, [wall_hits]
                .if rax != [seen_wall]
                    sound_tone 196, 25, 25
                .endif
            .endif
        .endif
    .endif
    invoke sync_events
endproc

; ---- test modes -----------------------------------------------------------------
; auto_steps(steps, check) -> rax = steps run
proc auto_steps, steps, check
    uses rbx
    xor ebx, ebx
    .while rbx u< [steps]
        .break qword [state] == ST_OVER
        .if qword [idle]                ; paddle never moves: lose every ball
            .if qword [state] == ST_SERVE
                invoke game_launch
            .endif
        .else
            invoke game_autopilot
        .endif
        invoke game_step
        .if qword [check]
            invoke game_check
            .if rax != 0
                eprint "physics check %d failed at step %d (ball %f, %f  v %f, %f  level %d)\n", rax, rbx, qword [ball_x], qword [ball_y], qword [ball_vx], qword [ball_vy], qword [level]
                quit 1
            .endif
        .endif
        inc rbx
    .endw
    return rbx
endproc

proc run_test, seed, steps, check
    uses rbx
    rand_seed qword [seed]
    invoke game_new
    invoke auto_steps, qword [steps], qword [check]
    mov rbx, rax
    print "steps %d  score %d  level %d  lives %d  bricks %d\n", rbx, qword [score], qword [level], qword [lives], qword [bricks_left]
    return 0
endproc

proc run_shot, file, seed, steps
    uses rbx, r12
    invoke SDL_Init, 0
    rand_seed qword [seed]
    invoke game_new
    invoke auto_steps, qword [steps], 0
    invoke SDL_CreateRGBSurfaceWithFormat, 0, WIN_W, WIN_H, 32, SDL_PIXELFORMAT_RGB888
    mov rbx, rax
    invoke SDL_CreateSoftwareRenderer, rbx
    mov r12, rax
    mov [renderer], r12
    invoke draw_frame, r12
    invoke draw_overlay
    invoke SDL_RenderPresent, r12
    invoke SDL_RWFromFile, qword [file], "wb"
    invoke SDL_SaveBMP_RW, rbx, rax, 1
    invoke SDL_DestroyRenderer, r12
    invoke SDL_FreeSurface, rbx
    invoke SDL_Quit
    print "saved %s (score %d)\n", qword [file], qword [score]
    return 0
endproc

; ---- the game ---------------------------------------------------------------------
proc run_window
    uses rbx, r12, r13, r14
    invoke SDL_Init, SDL_INIT_VIDEO
    .if eax != 0
        invoke SDL_GetError
        eprint "breakout: SDL_Init failed: %s\n", rax
        return 1
    .endif
    invoke SDL_CreateWindow, "Breakout", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN
    mov [window], rax
    .if rax == 0
        invoke SDL_GetError
        eprint "breakout: no window: %s\n", rax
        return 1
    .endif
    invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    .if rax == 0
        invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_SOFTWARE
    .endif
    mov [renderer], rax

    rand_seed
    invoke game_new
    sound_init                          ; (no audio device: silent game)
    mov qword [on_title], 1
    invoke sync_events
    time_mono
    mov r12, rax                        ; time of the last physics step
    mov r14, 1000000000 / STEPS_PER_S   ; ns per step
    .while qword [quit_now] == 0
        .while 1
            invoke SDL_PollEvent, event
            .break eax == 0
            mov eax, [event + ev_type]
            .if eax == SDL_QUIT
                mov qword [quit_now], 1
            .elseif eax == SDL_KEYDOWN
                mov eax, [event + ev_key_sym]
                movzx ecx, byte [event + ev_key_repeat]
                invoke handle_key, rax, rcx
            .elseif eax == SDL_MOUSEMOTION
                cvtsi2sd xmm0, dword [event + ev_motion_x]
                movq rax, xmm0
                invoke game_paddle_to, rax
            .elseif eax == SDL_MOUSEBUTTONDOWN
                .if qword [state] == ST_SERVE
                    invoke game_launch
                .endif
            .endif
        .endw
        time_mono
        mov r13, rax
        xor ebx, ebx
        .while 1
            mov rax, r13
            sub rax, r12
            .break rax < r14
            .if rbx == MAX_CATCH_UP
                mov r12, r13
                .break
            .endif
            .if qword [on_title] == 0
              .if qword [state] == ST_PLAY || qword [state] == ST_SERVE
                .if qword [autopilot]
                    invoke game_autopilot
                .else
                    invoke keyboard_paddle
                .endif
              .endif
              invoke game_step
            .endif
            add r12, r14
            inc rbx
        .endw
        invoke draw_frame, qword [renderer]
        invoke draw_overlay
        invoke sounds
        invoke SDL_RenderPresent, qword [renderer]
        invoke update_title
        invoke SDL_Delay, 1
    .endw
    invoke SDL_DestroyRenderer, qword [renderer]
    invoke SDL_DestroyWindow, qword [window]
    invoke SDL_Quit
    return 0
endproc

; parse_args(i) -> rax = number in argument i (0 if missing)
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
        str_eq rbx, "--check"
        mov r13, rax                    ; 1 = check the physics every step
        str_eq rbx, "--test"
        .if rax || r13
            invoke num_arg, 2
            mov r12, rax                ; seed
            invoke num_arg, 3           ; steps (rax)
            invoke run_test, r12, rax, r13
            return rax
        .endif
        str_eq rbx, "--idle"
        .if rax
            mov qword [idle], 1
            invoke num_arg, 2
            mov r12, rax
            invoke num_arg, 3
            invoke run_test, r12, rax, 1
            return rax
        .endif
        str_eq rbx, "--title-shot"
        .if rax
            mov qword [on_title], 1
            arg 2
            invoke run_shot, rax, 1, 0
            return rax
        .endif
        str_eq rbx, "--shot"
        .if rax
            invoke num_arg, 3
            mov r12, rax
            invoke num_arg, 4
            mov r13, rax
            arg 2
            invoke run_shot, rax, r12, r13
            return rax
        .endif
        eprint "usage: breakout | --test|--check|--idle SEED STEPS | --shot FILE SEED STEPS | --title-shot FILE\n"
        return 2
    .endif
    invoke run_window
endproc

section .rodata
hint_play:  db "", 0
hint_serve: db "    Space: serve", 0
hint_pause: db "    paused - P to continue", 0
hint_over:  db "    GAME OVER - Space for a new game", 0
hint_auto:  db "    [autopilot: O to stop]", 0
