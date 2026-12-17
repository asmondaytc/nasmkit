; main.asm - snake: window, input, timing; and two test modes
;
;   snake                         play
;   snake --test SEED STEPS       run the rules with the autopilot, no
;                                 window; print the result (for tests)
;   snake --title-shot FILE       the title screen into FILE (BMP)
;   snake --shot FILE SEED STEPS  the same, then draw one frame into FILE
;                                 (a BMP picture), still without a window
;
; Keys: arrows or WASD steer, P or Space pauses, Space/Enter starts again
; after a crash, O toggles the autopilot, Esc quits. The best score is kept
; in ~/.snake_best.

%include "proc.inc"
%include "sdl2.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "random.inc"
%include "time.inc"
%include "file.inc"
%include "snake.inc"
%include "game.inc"
%include "debug.inc"

%define MAX_CATCH_UP 5          ; steps run at most per frame after a stall

section .data
ns_per_ms:  dq 1000000.0

section .bss
window:     resq 1
renderer:   resq 1
event:      resb SDL_EVENT_SIZE
best:       resq 1
autopilot:  resq 1
quit_now:   resq 1
on_title:   resq 1                      ; 1 = showing the title screen
last_score: resq 1                      ; to notice when the snake eats
last_state: resq 1                      ; to notice the crash
text:       resb 64
title:      resb 160
lasttitle:  resb 160
bestpath:   resb 4096
numbuf:     resb 32

section .text
global main

; ---- best score file ------------------------------------------------------------
proc load_best
    uses rbx
    env_get "HOME"
    .if rax == 0
        return 0
    .endif
    sprint bestpath, 4096, "%s/.snake_best", rax
    read_file bestpath
    jerr .done                          ; no file yet
    mov rbx, rax
    parse_udec rbx
    mov [best], rax
    free_file rbx
.done:
endproc

proc save_best
    .if byte [bestpath] == 0
        return 0
    .endif
    sprint numbuf, 32, "%d\n", qword [best]
    write_file bestpath, numbuf, rax    ; (a failure only loses the record)
endproc

; ---- window title as the score board ------------------------------------------
proc update_title
    uses rbx
    lea rbx, [empty]
    .if qword [state] == ST_OVER
        lea rbx, [over_text]
    .elseif qword [state] == ST_PAUSE
        lea rbx, [pause_text]
    .elseif qword [autopilot]
        lea rbx, [auto_text]
    .endif
    sprint title, 160, "Snake    score %d    best %d%s", qword [score], qword [best], rbx
    str_eq title, lasttitle
    .if rax == 0                        ; only when it changed
        invoke SDL_SetWindowTitle, qword [window], title
        str_copy lasttitle, title, 160
    .endif
endproc

proc game_over
    mov rax, [score]
    .if rax > [best]
        mov [best], rax
        invoke save_best
    .endif
endproc

; ---- input -------------------------------------------------------------------------
proc handle_key, sym, repeat
    mov rax, [sym]
    .if rax == SDLK_UP || rax == 'w'
        invoke game_turn, DIR_UP
    .elseif rax == SDLK_DOWN || rax == 's'
        invoke game_turn, DIR_DOWN
    .elseif rax == SDLK_LEFT || rax == 'a'
        invoke game_turn, DIR_LEFT
    .elseif rax == SDLK_RIGHT || rax == 'd'
        invoke game_turn, DIR_RIGHT
    .elseif rax == SDLK_ESCAPE
        mov qword [quit_now], 1
    .elseif qword [repeat] != 0
        return 0                        ; held keys: only the arrows repeat
    .elseif qword [on_title]
        .if rax == SDLK_SPACE || rax == SDLK_RETURN
            mov qword [on_title], 0
            invoke game_reset
            sound_slide 300, 900, 150, 40
        .elseif rax == 'o'
            xor qword [autopilot], 1
            mov qword [on_title], 0
            invoke game_reset
        .endif
    .elseif rax == 'o'
        xor qword [autopilot], 1
    .elseif rax == 'p' || rax == SDLK_SPACE || rax == SDLK_RETURN
        mov rcx, [state]
        .if rcx == ST_OVER
            .if rax != 'p'
                invoke game_reset
                sound_slide 300, 900, 150, 40
            .endif
        .elseif rcx == ST_PLAY
            mov qword [state], ST_PAUSE
        .else
            mov qword [state], ST_PLAY
        .endif
    .endif
endproc

; ---- one step with the autopilot (used by both test modes) ------------------
proc auto_steps, steps
    uses rbx
    xor ebx, ebx
    .while rbx u< [steps]
        .break qword [state] == ST_OVER
        invoke game_autopilot
        invoke game_turn, rax
        invoke game_step
        inc rbx
    .endw
    return rbx
endproc

proc run_test, seed, steps
    uses rbx
    rand_seed qword [seed]
    invoke game_reset
    invoke auto_steps, qword [steps]
    mov rbx, rax
    lea rcx, [state_play]
    .if qword [state] == ST_OVER
        lea rcx, [state_over]
    .endif
    print "steps %d  score %d  length %d  %s\n", rbx, qword [score], qword [len], rcx
    return 0
endproc

proc run_shot, file, seed, steps
    uses rbx, r12
    mov qword [best], 42                ; (something to show)
    invoke SDL_Init, 0
    rand_seed qword [seed]
    invoke game_reset
    invoke auto_steps, qword [steps]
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
    .if eax != 0
        invoke SDL_GetError
        eprint "snake: cannot save the picture: %s\n", rax
        return 1
    .endif
    invoke SDL_DestroyRenderer, r12
    invoke SDL_FreeSurface, rbx
    invoke SDL_Quit
    print "saved %s (score %d)\n", qword [file], qword [score]
    return 0
endproc

; ---- on-screen text and sound effects -------------------------------------------
; text in a colour: color(r, g, b, a)
proc ink, r, g, b, a
    invoke SDL_SetRenderDrawColor, qword [renderer], qword [r], qword [g], qword [b], qword [a]
endproc

; draw_overlay() - score at the top; title, pause and game-over screens
proc draw_overlay
    .if qword [on_title] == 0
        sprint text, 64, "SCORE %d", qword [score]
        invoke ink, 200, 230, 190, 200
        text_draw qword [renderer], 10, 8, 2, text
        sprint text, 64, "BEST %d", qword [best]
        text_width text, 2
        mov rcx, WIN_W - 10
        sub rcx, rax
        text_draw qword [renderer], rcx, 8, 2, text
    .endif
    .if qword [on_title]
        invoke ink, 10, 11, 9, 240              ; (the board barely shows)
        invoke SDL_RenderFillRect, qword [renderer], 0
        invoke ink, 143, 212, 0, 255
        text_center qword [renderer], WIN_W / 2, 130, 12, "SNAKE"
        invoke ink, 230, 240, 220, 255
        text_center qword [renderer], WIN_W / 2, 290, 3, "press SPACE to play"
        invoke ink, 140, 160, 130, 255
        text_center qword [renderer], WIN_W / 2, 350, 2, `arrows or WASD steer    P pause\nO autopilot    Esc quit`
        sprint text, 64, "best score %d", qword [best]
        text_center qword [renderer], WIN_W / 2, 430, 2, text
    .elseif qword [state] == ST_PAUSE
        invoke ink, 230, 240, 220, 255
        text_center qword [renderer], WIN_W / 2, 240, 8, "PAUSED"
        invoke ink, 140, 160, 130, 255
        text_center qword [renderer], WIN_W / 2, 330, 2, "P to continue"
    .elseif qword [state] == ST_OVER
        invoke ink, 255, 90, 70, 255
        text_center qword [renderer], WIN_W / 2, 200, 8, "GAME OVER"
        invoke ink, 230, 240, 220, 255
        sprint text, 64, "score %d", qword [score]
        text_center qword [renderer], WIN_W / 2, 290, 4, text
        invoke ink, 140, 160, 130, 255
        text_center qword [renderer], WIN_W / 2, 350, 2, "SPACE to play again    Esc to quit"
    .endif
endproc

; sounds() - play an effect when something happened since the last frame
proc sounds
    mov rax, [score]
    .if rax > [last_score]
        sound_slide 520, 880, 70, 40            ; ate: a rising blip
    .endif
    mov rax, [score]                            ; (sound_slide changed rax)
    mov [last_score], rax
    mov rax, [state]
    .if rax == ST_OVER && qword [last_state] != ST_OVER
        sound_noise 250, 60                     ; crash
        sound_slide_then 300, 80, 350, 40
        mov rcx, [score]
        .if rcx > 0 && rcx >= [best]            ; (best already updated)
            sound_tone_then 523, 110, 40        ; a new record: C E G C
            sound_tone_then 659, 110, 40
            sound_tone_then 784, 110, 40
            sound_tone_then 1047, 250, 40
        .endif
    .endif
    mov rax, [state]                            ; (the sound macros overwrote rax)
    mov [last_state], rax
endproc

; ---- the game --------------------------------------------------------------------
proc run_window
    uses rbx, r12, r13, r14
    invoke SDL_Init, SDL_INIT_VIDEO
    .if eax != 0
        invoke SDL_GetError
        eprint "snake: SDL_Init failed: %s\n", rax
        return 1
    .endif
    invoke SDL_CreateWindow, "Snake", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN
    mov [window], rax
    .if rax == 0
        invoke SDL_GetError
        eprint "snake: no window: %s\n", rax
        return 1
    .endif
    invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    .if rax == 0
        invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_SOFTWARE
    .endif
    mov [renderer], rax

    rand_seed                           ; a different game every time
    invoke game_reset
    invoke load_best
    sound_init                          ; (no audio device: silent game)
    mov qword [on_title], 1
    time_mono
    mov r12, rax                        ; r12 = time of the last step (ns)
    .while qword [quit_now] == 0
        ; events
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
            .endif
        .endw
        ; steps: one per interval, catching up after a slow frame
        time_mono
        mov r13, rax                    ; now
        .if qword [state] == ST_PLAY && qword [on_title] == 0
            movsd xmm0, [interval]      ; ms -> ns
            mulsd xmm0, [ns_per_ms]
            cvttsd2si r14, xmm0
            xor ebx, ebx
            .while 1
                mov rax, r13
                sub rax, r12
                .break rax < r14
                .if rbx == MAX_CATCH_UP
                    mov r12, r13        ; too far behind: skip ahead
                    .break
                .endif
                .if qword [autopilot]
                    invoke game_autopilot
                    invoke game_turn, rax
                .endif
                invoke game_step
                add r12, r14
                inc rbx
                .if qword [state] == ST_OVER
                    invoke game_over
                    .break
                .endif
            .endw
        .else
            mov r12, r13                ; paused or over: time stands still
        .endif
        invoke draw_frame, qword [renderer]
        invoke draw_overlay
        invoke sounds
        invoke SDL_RenderPresent, qword [renderer]
        invoke update_title
        invoke SDL_Delay, 1
    .endw
    invoke game_over                    ; a record set before quitting counts too
    invoke SDL_DestroyRenderer, qword [renderer]
    invoke SDL_DestroyWindow, qword [window]
    invoke SDL_Quit
    return 0
endproc

proc main
    uses rbx, r12
    args_init_main
    crash_report
    arg 1
    mov rbx, rax
    .if rbx != 0
        str_eq rbx, "--test"
        .if rax
            arg 2
            parse_udec rax
            mov rbx, rax
            arg 3
            parse_udec rax
            invoke run_test, rbx, rax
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
            arg 3
            parse_udec rax
            mov rbx, rax
            arg 4
            parse_udec rax
            mov r12, rax                ; (arg changes rcx: keep it in r12)
            arg 2
            invoke run_shot, rax, rbx, r12
            return rax
        .endif
        eprint "usage: snake | snake --test SEED STEPS | snake --shot FILE SEED STEPS | snake --title-shot FILE\n"
        return 2
    .endif
    invoke run_window
endproc

section .rodata
empty:      db 0
over_text:  db "    GAME OVER - Space to play again", 0
pause_text: db "    paused - P to continue", 0
auto_text:  db "    [autopilot: O to stop]", 0
state_play: db "playing", 0
state_over: db "over", 0
