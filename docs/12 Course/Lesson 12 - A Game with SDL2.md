---
tags: [course, lesson]
---
# Lesson 12 - A Game with SDL2

**Goal:** write a complete graphical game: a window, an event loop, a fixed-step game loop that runs at the same speed everywhere, drawing, text and sound. And make it testable, with an autopilot that plays without a screen.

**You need:** every lesson before this one, especially [[Lesson 11 - Calling C and Floating Point]] (calling C, doubles) and [[Lesson 06 - Functions and the Stack]] (procs).

The programs are in `course/12-a-game/`.

![Catch after 900 steps with seed 7](../attachments/catch.png)

## 1. A window and the frame loop

SDL2 is a C library for windows, graphics, input and sound. [[sdl2.inc]] declares its functions and constants; including it (or [[game.inc]], which includes it) makes [[Building with nkbuild|nkbuild]] link SDL2. Because it is C, the program defines `main`.

Every SDL program has the same skeleton: create a window and a **renderer** (what you draw with), then loop forever: handle every waiting event, draw the whole picture, present it.

```nasm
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
```

`SDL_PollEvent` fills `event` and returns 1 while events are waiting, 0 when there are none: the inner loop empties the queue every frame, so the window always responds. An event is a 56-byte union whose first dword is its type; [[sdl2.inc]] names the fields this kit uses (`ev_type`, `ev_key_sym`, `ev_motion_x` …). With `SDL_RENDERER_PRESENTVSYNC`, `SDL_RenderPresent` waits for the screen's next refresh, which paces the loop (and the software fallback covers machines without a GPU driver). This program has no test output; it is built by the tests and run by you.

## 2. Separate the rules from the screen

A game is easier to write and to test when the **rules** know nothing about SDL: plain procs that change plain data in `.bss`. The picture is drawn *from* that data, and the input changes it through the same procs. The game in this lesson, "catch the falling blocks", is built that way:

- **The rules:** `new_game`, `spawn` (a block at a random x), `move_paddle` (clamped to the window), and `step`, one tick of the world: blocks fall, a block touching the paddle is caught (and the fall speeds up), a block past the bottom costs a life. `step` returns what happened, so the caller can play the right sound.
- **The autopilot:** `autopilot` steers towards the lowest block, with the same `move_paddle` a player uses.
- **The picture:** `draw` paints everything from the data, plus the title or game-over screen on top.

Because of that split, `catch --test SEED STEPS` can play a whole game without a window: seed the random numbers, then call `autopilot` and `step` in a loop. The same seed always gives the same game, so its result is an exact test. `--shot FILE SEED STEPS` does the same and then draws one frame into an image in memory (a *software renderer* on an SDL surface, no window needed) and saves it; the picture at the top of this note is `catch --shot catch.bmp 7 900`.

## 3. The fixed-step game loop

How far should a block fall per frame? If it moves a fixed amount every frame, the game runs twice as fast on a 120 Hz screen as on a 60 Hz one. If it moves "speed × time since the last frame", collisions depend on how long a frame took. The usual answer, used here, is a **fixed step**:

```nasm
time_mono                           ; now, in nanoseconds
mov r13, rax
.while 1
    mov rax, r13
    sub rax, r12                    ; time not yet simulated
    .break rax < NS_PER_STEP
    ...input, step...
    add r12, NS_PER_STEP            ; r12 = time simulated so far
.endw
```

The world always advances in steps of exactly 1/120 s, as many as the real time allows: none on a fast frame, two or three after a slow one. The rules see only whole steps, so the game behaves identically on every machine, and identically in `--test` mode, where there is no clock at all. After a long stall (the window was dragged, say) more than 10 steps behind, the loop skips ahead instead of fast-forwarding through it. [[time_mono]] reads a clock that never jumps backwards (unlike the time of day).

Held keys are read inside the step with `SDL_GetKeyboardState`, an array with one byte per key, 1 while it is held: that gives smooth movement, where key *events* would only move the paddle on each key repeat. Indices 79/80 are the right/left arrow and 4/7 the A and D keys ([[SDL2 Constants]]).

## 4. Text and sound

[[game.inc]] adds the two things SDL2 lacks on its own:

- **Text** in a built-in 5×7 pixel font, in the renderer's current colour: [[text_draw]] `REN, X, Y, SCALE, STR`, [[text_center]] (each line centred on X) and [[text_width]] (for right-aligning: `LIVES 3` ends 12 pixels from the edge). A string may be a literal or a buffer filled with [[sprint]]; `\n` starts a new line.
- **Sound**, generated while the game runs, so there are no sound files: [[sound_tone]] `FREQ, MS, VOL` beeps, [[sound_slide]] glides from one pitch to another, [[sound_noise]] is a crash. Each starts at once; the `_then` forms queue after the current sound, so the game-over noise is followed by a falling slide. [[sound_init]] returning −1 (no audio device) is harmless: the sound calls then do nothing.

## 5. The whole game

```nasm
; catch.asm - lesson 12: catch the falling blocks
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
block_rgb:  resq MAX_BLOCKS         ; colour number 0..3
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
                    inc qword [score]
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
        sprint text, 64, "you caught %d", qword [score]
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
    invoke SDL_CreateWindow, "Catch!", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, W, H, SDL_WINDOW_SHOWN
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
            print "steps %d  caught %d  missed %d  lives %d\n", rax, qword [score], qword [missed], qword [lives]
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
```

The test run, with `--test 7 20000`:

```text
steps 1958  caught 29  missed 3  lives 0
```

The game lasted 1958 steps (16 seconds of game time) and the autopilot caught 29 blocks before its third miss. It is a good player at first, but as the speed rises two blocks can land too far apart to reach both.

Some details to notice:

- **Doubles for smooth speed.** Block heights and the fall speed are doubles: 1.5 pixels per step growing by 0.08 a catch could not be done in whole pixels. The collision test converts to integers with `cvttsd2si` ([[Lesson 11 - Calling C and Floating Point]]).
- **The spawn rate** depends on the score: `70 − score` steps between blocks, but never fewer than 22.
- **A label is one name.** The data label `auto_on` cannot be called `autopilot` too, since that is the proc. NASM reports "label inconsistently redefined".
- **Memory in conditions needs a size:** `.if qword [spawn_timer] >= rax`. Without `qword`, proc.inc stops with a message saying so.
- **`local rect:16`** in `box` reserves 16 bytes on the stack for an `SDL_Rect` (four ints).
- **[[crash_report]]** at the top of `main`: if the game crashes, it prints the faulting address and registers instead of a bare "Segmentation fault".

To play: `tools/nkbuild course/12-a-game/catch.asm && course/12-a-game/build/catch` (or `nk run course/12-a-game/catch.asm`, which does both). Space starts, the mouse or arrows move, `O` lets the autopilot play, Esc quits.

## Exercises

1. **Bouncing ball.** A ball moves across the window and bounces off all four sides, with a high beep for the side walls and a lower one for the top and bottom. Give it a `--test STEPS` mode that counts the bounces without opening a window.
2. **Banner.** Without a window, draw three centred lines of text in a box onto a 480 × 200 image and save it as a BMP. Print the size of the text block.
3. **Golden blocks.** Change the game: one block in eight is gold and worth 5 points, and every 25 points give an extra life (at most 5).

## Solutions

### 1. Bouncing ball

```nasm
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
```

With `--test 1000`:

```text
side walls 8, top/bottom 6, ball at 100,296
```

`move` holds the rules and knows nothing of SDL, so `--test` checks the same code the window runs (the counts match a few lines of Python doing the same arithmetic). The bounce test looks at the position the ball *would* have: if that is outside, the velocity is reversed and the ball stays put for this step, so it can never get stuck in a wall. The window version is paced with `SDL_Delay`: simple, but the speed then depends on the machine. Compare with catch.asm's fixed step.

### 2. Banner

```nasm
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
```

```text
text: 321 x 75 pixels
saved build/banner.bmp
```

![The banner](../attachments/banner.png)

The font is 6 × SCALE pixels a character and 9 × SCALE a line (7 for the letters, 2 between lines), so three lines are (3 × 9 − 2) × 3 = 75 pixels high, the last line needing no gap, and the longest line, "by building things" (18 characters, the last without its 1-pixel gap), 18 × 18 − 3 = 321 wide. That centres the block vertically. `text_center` centres every line on its own. A BMP is one function, `SDL_SaveBMP_RW`, whatever was drawn.

### 3. Golden blocks

Only a few lines change; here they are as a diff against catch.asm (the whole program is `sol3_catch_bonus.asm`):

```diff
@@ -1,4 +1,7 @@
-; catch.asm - lesson 12: catch the falling blocks
+; sol3_catch_bonus.asm - lesson 12, exercise 3: catch.asm with two extras
+;   * one block in 8 is golden: it is worth 5 points
+;   * every 25 points give an extra life (at most 5)
+; Changes from catch.asm are marked "; bonus".
 ;   catch                          play: mouse or arrows/A/D move the paddle
 ;   catch --test SEED STEPS        the autopilot plays without a window
 ;   catch --shot FILE SEED STEPS   the same, then one frame into FILE (BMP)
@@ -39,7 +42,8 @@
 block_x:    resq MAX_BLOCKS         ; left edge, pixels
 block_y:    resq MAX_BLOCKS         ; top edge, pixels (double)
 block_on:   resq MAX_BLOCKS         ; 1 = falling
-block_rgb:  resq MAX_BLOCKS         ; colour number 0..3
+block_rgb:  resq MAX_BLOCKS         ; colour number 0..3, 4 = gold   ; bonus
+next_life:  resq 1                  ; score that earns the next life ; bonus
 paddle_x:   resq 1                  ; centre, pixels
 fall:       resq 1                  ; double: current fall speed
 spawn_timer: resq 1
@@ -55,6 +59,7 @@
 
 section .rodata
 palette:    db 240,190,40,  90,200,250,  250,110,90,  150,220,90
+            db 255,215,0                                        ; bonus: gold
 
 section .text
 global main
@@ -69,6 +74,7 @@
     mov qword [score], 0
     mov qword [missed], 0
     mov qword [lives], 3
+    mov qword [next_life], 25           ; bonus
     mov qword [state], ST_PLAY
 endproc
 
@@ -84,6 +90,10 @@
             movsd [block_y + rbx*8], xmm0
             rand_range 4
             mov [block_rgb + rbx*8], rax
+            rand_range 8                        ; bonus: 1 in 8 is gold
+            .if rax == 0
+                mov qword [block_rgb + rbx*8], 4
+            .endif
             mov qword [block_on + rbx*8], 1
             return 0
         .endif
@@ -139,7 +149,18 @@
                 lea r9, [rax + PADDLE_W]
                 .if r8 > rax && rcx < r9
                     mov qword [block_on + rbx*8], 0
-                    inc qword [score]
+                    mov rax, 1
+                    .if qword [block_rgb + rbx*8] == 4  ; bonus: gold counts 5
+                        mov rax, 5
+                    .endif
+                    add [score], rax
+                    mov rax, [score]                    ; bonus: extra lives
+                    .while rax >= [next_life]
+                        add qword [next_life], 25
+                        .if qword [lives] < 5
+                            inc qword [lives]
+                        .endif
+                    .endw
                     movsd xmm0, [fall]          ; faster, up to a limit
                     addsd xmm0, [fall_up]
                     .if xmm0 f> qword [fall_max]
@@ -263,7 +284,7 @@
         invoke ink, 255, 90, 70, 255
         text_center qword [renderer], W / 2, 170, 7, "GAME OVER"
         invoke ink, 230, 230, 240, 255
-        sprint text, 64, "you caught %d", qword [score]
+        sprint text, 64, "%d points", qword [score]
         text_center qword [renderer], W / 2, 250, 3, text
         invoke ink, 130, 140, 170, 255
         text_center qword [renderer], W / 2, 300, 2, "SPACE to play again"
@@ -309,7 +330,7 @@
     .if eax != 0
         fail "catch: no video"
     .endif
-    invoke SDL_CreateWindow, "Catch!", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, W, H, SDL_WINDOW_SHOWN
+    invoke SDL_CreateWindow, "Catch! (bonus)", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, W, H, SDL_WINDOW_SHOWN
     mov [window], rax
     invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
     .if rax == 0
@@ -414,7 +435,7 @@
             mov r12, rax
             invoke num_arg, 3
             invoke auto_run, r12, rax
-            print "steps %d  caught %d  missed %d  lives %d\n", rax, qword [score], qword [missed], qword [lives]
+            print "steps %d  points %d  missed %d  lives %d\n", rax, qword [score], qword [missed], qword [lives]
             return 0
         .endif
         str_eq rbx, "--shot"
```

With `--test 7 20000`:

```text
steps 1134  points 15  missed 3  lives 0
```

A colour number of 4 marks a gold block, and the palette gets a fifth colour, so drawing needed no change at all. The extra-life test is a `.while`, not an `.if`: a gold block can jump the score past two thresholds at once (24 → 29 passes 25; 49 → 54 passes 50). The same seed now gives a different game, because the extra `rand_range` call per block changes every random number after it. That is why the expected output of a seeded test must be regenerated after any change to the rules.

## Going further

You have now built a complete program from the kit's pieces. Where to go from here (the next lessons go on with full-screen terminal programs, SIMD and the everyday way of working):

- **Read the applications:** [[Application - snake]] (a terminal game) and [[Application - breakout]] (SDL2, with a title screen, levels, text and sound): complete programs built from the same pieces, each a few hundred lines.
- **The reference:** [[game.inc]], [[sdl2.inc]] and [[Recipe - SDL2 Game Loop]]; [[libnasmkit Routines]] for everything the library offers; the instruction notes, starting at [[x86-64 Instruction Set]], when you want to know exactly what an instruction does.
- **Bigger programs:** [[Multi-file Projects]] splits a program over several files, built as one project (an `nkproject` file).
- **Ideas for this game:** a high score saved to a file ([[write_file]]), blocks that drift sideways, a two-player mode on one keyboard.

Next: [[Lesson 13 - Full-screen Programs with ncurses]]
