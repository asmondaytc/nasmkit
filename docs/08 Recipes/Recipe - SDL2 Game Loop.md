---
tags: [recipe, layer/sdl2]
---
# Recipe - SDL2 Game Loop

**Goal:** the frame loop every game needs: handle events, measure the time since the last frame, move things according to the keys held down, draw, and wait for the next frame.

## The program

A green square moves smoothly with the arrow keys (several at once for diagonals) inside a drawn border; Esc or closing the window quits and prints how many frames were drawn.

```nasm
; game.asm - SDL2 game loop: events, frame timing, held keys, rectangles
;   arrow keys move the square (held keys, smooth); Esc or close quits
%include "sdl2.inc"

extern printf

%define WIN_W    640
%define WIN_H    480
%define SIZE     40
%define SPEED    300                    ; pixels per second
%define FRAME_MS 16                     ; about 60 frames per second

; SDL_Scancode values (index into the SDL_GetKeyboardState array)
%define SDL_SCANCODE_RIGHT 79
%define SDL_SCANCODE_LEFT  80
%define SDL_SCANCODE_DOWN  81
%define SDL_SCANCODE_UP    82

section .rodata
cstr win_title, "SDL2 game loop - arrows move, Esc quits"
cstr err_fmt,   "SDL error: %s", 10
cstr stats_fmt, "%u frames in %u ms", 10

section .data
pos_x:  dq (WIN_W - SIZE) / 2 * 1000    ; position in 1/1000 pixel units
pos_y:  dq (WIN_H - SIZE) / 2 * 1000
player: istruc SDL_Rect
          at SDL_Rect.x, dd 0
          at SDL_Rect.y, dd 0
          at SDL_Rect.w, dd SIZE
          at SDL_Rect.h, dd SIZE
        iend
border: istruc SDL_Rect
          at SDL_Rect.x, dd 10
          at SDL_Rect.y, dd 10
          at SDL_Rect.w, dd WIN_W - 20
          at SDL_Rect.h, dd WIN_H - 20
        iend

section .bss
event:  resb SDL_EVENT_SIZE
keys:   resq 1                  ; const Uint8* from SDL_GetKeyboardState
frames: resq 1
t_start: resq 1

section .text
global main

; clamp rax to 0 .. rcx
clamp:
    test rax, rax
    jns .not_neg
    xor eax, eax
.not_neg:
    cmp rax, rcx
    jle .ok
    mov rax, rcx
.ok:
    ret

cfunc main
    ccall SDL_Init, SDL_INIT_VIDEO
    test eax, eax
    jnz .fail
    ccall SDL_CreateWindow, win_title, SDL_WINDOWPOS_CENTERED, \
          SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN
    test rax, rax
    jz .fail
    mov r12, rax                        ; r12 = window
    ccall SDL_CreateRenderer, r12, -1, SDL_RENDERER_ACCELERATED
    test rax, rax
    jz .fail
    mov r13, rax                        ; r13 = renderer
    ccall SDL_GetKeyboardState, 0       ; valid for the whole program
    mov [keys], rax

    ccall SDL_GetTicks                  ; eax = ms since SDL_Init (Uint32)
    mov eax, eax                        ; 32-bit result: clear the upper half
    mov [t_start], rax
    mov r14, rax                        ; r14 = time of the previous frame

.frame:
    ; 1. events: drain the queue
.poll:
    ccall SDL_PollEvent, event
    test eax, eax
    jz .timing
    mov eax, [event + ev_type]
    cmp eax, SDL_QUIT
    je .quit
    cmp eax, SDL_KEYDOWN
    jne .poll
    cmp dword [event + ev_key_sym], SDLK_ESCAPE
    je .quit
    jmp .poll

    ; 2. timing: r15 = milliseconds since the previous frame
.timing:
    ccall SDL_GetTicks
    mov eax, eax
    mov r15, rax
    sub r15, r14
    mov r14, rax

    ; 3. update: held keys move by SPEED * dt (pixels/s * ms = 1/1000 px)
    mov rbx, [keys]
    mov rax, r15
    imul rax, rax, SPEED                ; rax = distance this frame
    cmp byte [rbx + SDL_SCANCODE_LEFT], 0
    je .no_left
    sub [pos_x], rax
.no_left:
    cmp byte [rbx + SDL_SCANCODE_RIGHT], 0
    je .no_right
    add [pos_x], rax
.no_right:
    cmp byte [rbx + SDL_SCANCODE_UP], 0
    je .no_up
    sub [pos_y], rax
.no_up:
    cmp byte [rbx + SDL_SCANCODE_DOWN], 0
    je .no_down
    add [pos_y], rax
.no_down:
    mov rax, [pos_x]
    mov rcx, (WIN_W - SIZE) * 1000
    call clamp
    mov [pos_x], rax
    mov rax, [pos_y]
    mov rcx, (WIN_H - SIZE) * 1000
    call clamp
    mov [pos_y], rax
    ; convert to whole pixels for the SDL_Rect (dword fields)
    mov rax, [pos_x]
    xor edx, edx
    mov ecx, 1000
    div rcx
    mov [player + SDL_Rect.x], eax
    mov rax, [pos_y]
    xor edx, edx
    div rcx
    mov [player + SDL_Rect.y], eax

    ; 4. draw: clear, outline, filled square, present
    ccall SDL_SetRenderDrawColor, r13, 16, 20, 32, 255
    ccall SDL_RenderClear, r13
    ccall SDL_SetRenderDrawColor, r13, 90, 90, 120, 255
    ccall SDL_RenderDrawRect, r13, border
    ccall SDL_SetRenderDrawColor, r13, 80, 200, 120, 255
    ccall SDL_RenderFillRect, r13, player
    ccall SDL_RenderPresent, r13
    inc qword [frames]

    ; 5. wait for the rest of the frame
    ccall SDL_GetTicks
    mov eax, eax
    sub rax, r14                        ; time spent on this frame
    cmp rax, FRAME_MS
    jae .frame
    mov rdi, FRAME_MS
    sub rdi, rax
    ccall SDL_Delay, rdi
    jmp .frame

.quit:
    ccall SDL_GetTicks
    mov eax, eax
    sub rax, [t_start]
    ccall printf, stats_fmt, qword [frames], rax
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
```

```sh
tools/nkbuild game.asm && build/game
```

Run with SDL's dummy video driver, nothing is shown, which is handy for checking the loop. SDL turns `SIGTERM` (sent by `timeout`) into an `SDL_QUIT` event, so the program leaves through its normal exit path (`timeout` itself still reports 124):

```text
$ SDL_VIDEODRIVER=dummy timeout 2 build/game
125 frames in 2009 ms
```

About 62 frames per second: the 16 ms frame budget plus the time to draw.

## Step by step

### 1. Set-up
`SDL_Init(SDL_INIT_VIDEO)`, then `SDL_CreateWindow` and `SDL_CreateRenderer`, each checked; on failure `SDL_GetError` gives the reason ([[Example - sdl_demo]] has the same code). Window and renderer stay in `r12`/`r13`, saved by [[cfunc]] and preserved by every C call.

### 2. Keyboard state
`SDL_GetKeyboardState(NULL)` returns a pointer to an array of bytes, one per *scancode* (physical key position): 1 while the key is held, 0 otherwise. SDL updates the array as it processes events, so after `SDL_PollEvent` it is current. The pointer is valid for the whole program; fetch it once.

Scancodes are not the same numbers as the key symbols (`SDLK_*`) in key events. [[sdl2.inc]] defines `SDLK_*` but not scancodes, so the four arrow scancodes are `%define`d at the top of the program (values from `SDL_scancode.h`).

Use key **events** for things that happen once per press (quit, jump, menu), and the keyboard **state** for things that last as long as the key is held (movement).

### 3. Events
`SDL_PollEvent(&event)` returns 1 and fills the 56-byte buffer while events are waiting, 0 when the queue is empty. Drain the queue every frame, or the window stops responding. The type is the dword at `ev_type`; for `SDL_KEYDOWN`, the key symbol is at `ev_key_sym` ([[SDL2 Constants]]).

### 4. Timing
`SDL_GetTicks` returns milliseconds since `SDL_Init` as a `Uint32` in `eax`. The upper half of `rax` is not guaranteed to be zero after a function returns a 32-bit value, so `mov eax, eax` clears it before the value is used as 64 bits. (Writing any 32-bit register zeroes the upper half.)

Each frame computes `dt` = now - previous frame (`r15`). Movement is `SPEED * dt`, so the square moves 300 pixels per second whatever the frame rate.

### 5. Fixed-point positions
At 60 fps a frame moves 300 × 16 / 1000 = 4.8 pixels. Integer pixels would lose the 0.8 every frame. The position is kept in thousandths of a pixel instead (pixels/second × milliseconds = 1/1000 pixel), and divided by 1000 only to fill the `SDL_Rect`. `div rcx` divides `rdx:rax` by `rcx`, so `rdx` is zeroed first. The `clamp` helper keeps the position inside the window; the positions are always positive when divided.

The alternative is doubles in `xmm` registers (`cvtsi2sd`, `mulsd`, `cvttsd2si`); see [[Doubles and SSE Registers]].

### 6. Drawing
Clear with `SDL_SetRenderDrawColor` + `SDL_RenderClear`, then draw: `SDL_RenderDrawRect` for an outline, `SDL_RenderFillRect` for a filled rectangle, both taking a pointer to an `SDL_Rect` (`x`, `y`, `w`, `h` as dwords, built with `istruc` from the `SDL_Rect` structure in [[sdl2.inc]]). `SDL_RenderPresent` shows the frame. `SDL_RenderDrawLine(r, x1, y1, x2, y2)` and `SDL_RenderDrawPoint(r, x, y)` take integers directly.

### 7. Frame pacing
After presenting, the loop measures how long the frame took and calls `SDL_Delay` for the rest of the 16 ms. Alternatively create the renderer with `SDL_RENDERER_PRESENTVSYNC` and let `SDL_RenderPresent` wait for the display, as [[Example - sdl_demo]] does; the `dt` timing keeps the speed right either way.

### 8. Clean-up
On quit: print the statistics with `printf` (`%u` with the values in `rsi`, `rdx`; [[ccall]] sets `al = 0` for variadic calls), destroy renderer and window, `SDL_Quit`, return 0.

## Variations

- **Text and sound:** include [[game.inc]] (it brings in `sdl2.inc`), call [[sound_init]] after `SDL_Init`, then draw a score with [[sprint]] + [[text_draw]] after clearing the frame, and play [[sound_tone]] / [[sound_slide]] / [[sound_noise]] when something happens. A complete small program is in [[game.inc#A complete program]].
- **Mouse:** `SDL_GetMouseState(&x, &y)` fills two `int`s and returns the button mask; or handle `SDL_MOUSEMOTION` / `SDL_MOUSEBUTTONDOWN` events and read `ev_motion_x` / `ev_button_x` (dwords).
- **Collision of two rectangles:** they overlap when `a.x < b.x + b.w` and `b.x < a.x + a.w` and the same for `y`; four `cmp`/`jge` pairs on dwords.
- **Random numbers:** [[random.inc]] ([[rand_range]] for a die, [[rand_seed]] with a number for a repeatable game); or declare `extern rand` and `ccall rand` (result in `eax`).
- **Pause on focus loss:** handle `SDL_WINDOWEVENT` (type 0x200, not in `sdl2.inc`; `%define` it).
- **Pixels:** `SDL_CreateTexture` + `SDL_UpdateTexture` from a buffer you fill yourself, then `SDL_RenderCopy`.
- **Message box:** `SDL_ShowSimpleMessageBox(0, title, text, window)` for a quick dialog.

All functions used here are declared in [[sdl2.inc]], except `printf` (declared with `extern` in the program).

## See also
- [[Application - snake]]: a complete game on this loop, with a fixed time step, a turn queue and headless tests
- [[Application - breakout]]: a game with continuous physics in doubles, mouse and held-key input, a title screen and sound
- [[game.inc]]: text and sound for SDL games
- [[Example - sdl_demo]]
- [[sdl2.inc]], [[SDL2 Constants]]
- [[Recipe - Measure Time and Sleep]]: timing without SDL
- [[Recipe - Call Any C Function]]
