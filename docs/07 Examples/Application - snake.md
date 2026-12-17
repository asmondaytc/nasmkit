---
tags: [example, application]
---
# Application - snake

The classic Snake game for SDL2, in about 830 lines of assembly over three source files. It shows how a real-time game is put together with nasmkit: a fixed-step game loop, keyboard input with a turn queue, rules kept separate from drawing, doubles for the speed, random food placement, a title screen and messages drawn with [[game.inc]]'s pixel font, sound effects, a score file, and test modes that check both the rules and the picture without a window.

![Snake after 400 steps with seed 7](../attachments/snake.png)

*A frame rendered by `snake --shot FILE 7 400` (no window involved): the snake has eaten 23 times, its head (with eyes) is moving up towards the food. The score and best score are drawn in the window (`--shot` shows a sample record of 42).*

![The title screen](../attachments/snake-title.png)

*The title screen, rendered by `snake --title-shot FILE`.*

## Playing

```sh
nkbuild apps/snake          # or F7 on any of its files in Lite XL
apps/snake/build/snake
```

| Key | What it does |
|---|---|
| Space or Enter | start (on the title screen) |
| arrows or W A S D | steer |
| P or Space | pause / continue |
| Space or Enter | play again after a crash |
| O | autopilot on/off (the snake plays itself); on the title screen it starts a game on autopilot |
| Esc | quit |

The game starts on a title screen. While playing, the score and the best score are drawn at the top of the board; "PAUSED" and "GAME OVER" appear in the middle (the window title shows the same information). Eating plays a short rising blip, a crash a noise and a falling tone, and a new record a four-note tune. The snake speeds up by 3% with every piece of food, down to 55 ms per step. The best score is kept in `~/.snake_best`.

## Building and running

```text
$ nkbuild apps/snake
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I ~/development/nasmkit/include/ -I .../apps/snake/include/ ... src/draw.asm
+ nasm -f elf64 -g -F dwarf ... src/game.asm
+ nasm -f elf64 -g -F dwarf ... src/main.asm
+ gcc -no-pie -g -o .../apps/snake/build/snake .../draw.o .../game.o .../main.o .../libnasmkit.a -lSDL2
built: .../apps/snake/build/snake
```

`nkbuild` links with `gcc` and the SDL2 libraries because the sources include [[game.inc]] (which brings in [[sdl2.inc]]) and define `main` (see [[Building with nkbuild#Linking rules]]). The `nkproject` file is three lines: `name = snake`, `sources = src/*.asm`, `include = include` (see [[Multi-file Projects]]).

## How it is organised

| File | Lines | What it holds |
|---|---|---|
| `include/snake.inc` | 36 | board size, directions, states, and `extern` declarations of everything shared |
| `src/game.asm` | 245 | the rules: movement, growth, collisions, food, the turn queue, the autopilot. **No SDL at all.** |
| `src/draw.asm` | 148 | one frame: board, food, snake, eyes, the dimming overlay |
| `src/main.asm` | 404 | the window, events, timing, the title screen and messages, sound effects, the score file, and the test modes |

Keeping the rules free of SDL is what makes them testable: `--test` runs `game.asm` with no window, no display and no timing, and the test suite compares the result with an independent model of the game.

The header follows the project rule: shared symbols are declared `extern` in `snake.inc`, every file includes it, and the defining file writes no `global` (see [[Multi-file Projects]]).

```nasm
%define GRID_W      32
%define GRID_H      24
%define CELL        24                      ; pixels per cell
%define WIN_W       (GRID_W * CELL)
%define WIN_H       (GRID_H * CELL)
%define MAX_LEN     (GRID_W * GRID_H)

extern game_step                ; game_step() -> rax = 1 if food was eaten
extern game_segment             ; game_segment(i) -> rax = x, rdx = y (0 = head)
extern draw_frame               ; draw_frame(renderer)
```

## The data: a ring buffer and an occupancy grid

The snake's cells are kept in two byte arrays, `seg_x` and `seg_y`, used as a **ring buffer** of `MAX_LEN` entries. `[head]` is the index of the head; the segment behind it is at `head - 1`, then `head - 2`, wrapping around at 0. Moving the snake is then constant work, whatever its length:

- the head moves: `head + 1` (wrapping), and the new cell is written there;
- the tail moves: nothing is copied, the tail is simply `len` entries behind the head.

A second array, `occ`, has one byte per board cell: 1 if a segment is on it. "Did the snake hit itself?" is then **one memory load** (`.if byte [occ + r14] != 0`) instead of a walk along the body. The two structures are kept in step: `game_step` clears the tail's `occ` byte before it checks the new head cell (so the head may move into the cell the tail is just leaving), and sets the new head's byte.

`game_segment(i)` turns a segment number into a ring position and returns its cell in `rax`, `rdx`; drawing and the autopilot use it, so only `game.asm` knows about the ring.

## Food: chosen among the free cells

```nasm
proc place_food
    uses rbx, r12
    mov rax, MAX_LEN
    sub rax, [len]
    .if rax == 0
        return 0                    ; the board is full
    .endif
    rand_range rax                  ; which free cell: 0 .. free-1
    mov r12, rax
    xor ebx, ebx
    .while 1
        .if byte [occ + rbx] == 0
            .break r12 == 0
            dec r12
        .endif
        inc rbx
    .endw
    mov rax, rbx                    ; cell -> x, y
    xor edx, edx
    mov ecx, GRID_W
    div rcx
    mov [food_y], rax
    mov [food_x], rdx
endproc
```

The usual approach, "pick a random cell and try again if the snake is on it", gets slower and slower as the snake fills the board, and never ends when the board is full. Here the free cells are counted (`MAX_LEN - len`), [[rand_range]] picks one of them with every free cell equally likely, and one pass over `occ` finds it: no retries, no bias, and a full board is handled. `.while 1` with a conditional [[break|.break]] is the natural loop for "scan until found" (see [[while|.while]]).

## Input: a queue of turns

```nasm
proc game_turn, d
    mov rax, [dir]
    mov rcx, [queued]
    .if rcx > 0
        mov rax, [queue + rcx*8 - 8]    ; compare with the last queued turn
    .endif
    mov rdx, [d]
    .if rdx == rax
        return 0                        ; same direction
    .endif
    xor rax, 2                          ; the opposite direction
    .if rdx == rax || rcx >= 2
        return 0                        ; U-turn, or the queue is full
    .endif
    mov [queue + rcx*8], rdx
    inc qword [queued]
endproc
```

Keys arrive faster than steps. If a key press only set the direction, pressing Up then Left quickly (to turn around a corner) would lose the Up, and Up-then-Down within one step would make the snake reverse into itself. So turns go into a two-entry queue, and `game_step` takes one turn per step. A turn is checked against the **last queued** direction, not the current one. Directions are numbered 0 up, 1 right, 2 down, 3 left, so the opposite direction is `dir xor 2`.

## Timing: a fixed step, with a catch-up limit

```nasm
        time_mono
        mov r13, rax                    ; now
        .if qword [state] == ST_PLAY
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
                ...
                invoke game_step
                add r12, r14
                inc rbx
                ...
            .endw
        .else
            mov r12, r13                ; paused or over: time stands still
        .endif
```

The game draws as many frames as the display shows (60 or more with VSync), but the snake moves at its own pace: one step every `interval` milliseconds, measured on the monotonic clock ([[time_mono]]). `r12` holds the time the last step was due. Each frame runs as many steps as are due, so the speed is the same on a slow or a fast machine. `r12` advances by exactly one interval per step (not "now"), so small delays do not add up.

After a long stall (the window was dragged, the machine was busy) that would mean dozens of steps at once, and the snake would jump across the board into a wall. `MAX_CATCH_UP` (5) limits that: beyond it, the clock is reset to now. While paused or after a crash, `r12` follows the clock, so the game does not rush to catch up when it continues.

## Speed: a double, compared with f<

```nasm
    .if rbx
        inc qword [len]
        inc qword [score]
        movsd xmm0, [interval]          ; speed up, down to a limit
        mulsd xmm0, [speedup]           ; 0.97
        .if xmm0 f< qword [fastest]     ; 55.0
            movsd xmm0, [fastest]
        .endif
        movsd [interval], xmm0
```

Multiplying by 0.97 makes each piece of food a little harder than the last, which a whole number of milliseconds cannot do smoothly. The `f<` condition compares doubles with `ucomisd` and the right jumps (see [[if|.if]]); before `proc.inc` had it, this needed a hand-picked `jcc` and care with NaN.

## Drawing

`draw_frame(renderer)` paints everything every frame with filled rectangles: there are only a few hundred, which is nothing for SDL.

- **Board:** the renderer is cleared to the dark colour, then the lighter cells of the checkerboard (where `x + y` is odd) are filled: `test al, 1` then `.if !zero`.
- **Food:** a red cell shrunk by 4 pixels, with a 4×4 highlight in its corner.
- **Snake:** drawn tail first, so the head ends up on top. The head is bright; the body's green value is `215 - 2 * i`, never below 120, so the snake fades towards its tail. Cells are shrunk by 2 pixels, which leaves the thin gaps that show the segments.
- **Eyes:** two 4×4 dark squares on the side of the head the snake is moving towards.
- **Overlay:** when paused or over, a see-through rectangle covers the board. That needs `SDL_SetRenderDrawBlendMode` with `SDL_BLENDMODE_BLEND`, so that the alpha of the colour (120 or 140) counts.

Small helper procs (`color`, `box`, `cell`) keep the drawing code short: `invoke cell, rbx, r12, 0`. Note that a proc argument cannot be named like a register: `cx` (the 16-bit `rcx`) was rejected when this file was written, and `cell` takes `col, row`.

## Title screen, text and sound

Everything that is text or sound lives in `main.asm`, on top of the picture `draw_frame` makes. After drawing the board, every frame calls `draw_overlay`, which uses [[text_draw]] and [[text_center]] from [[game.inc]]:

```nasm
    .elseif qword [state] == ST_OVER
        invoke ink, 255, 90, 70, 255
        text_center qword [renderer], WIN_W / 2, 200, 8, "GAME OVER"
        invoke ink, 230, 240, 220, 255
        sprint text, 64, "score %d", qword [score]
        text_center qword [renderer], WIN_W / 2, 290, 4, text
```

(`ink` sets the renderer's draw colour; the text macros draw in whatever colour is set.) The best score on the right is placed with [[text_width]]: `x = WIN_W - 10 - width`. The title screen covers the board with an almost opaque rectangle (alpha 240) so the snake waiting underneath does not show through the text.

**Sound effects without touching the rules.** `game.asm` knows nothing about sound; it only changes `score` and `state`. Once per frame, after drawing, `sounds` compares them with the values it saw last frame:

```nasm
proc sounds
    mov rax, [score]
    .if rax > [last_score]
        sound_slide 520, 880, 70, 40            ; ate: a rising blip
    .endif
    mov [last_score], rax
    mov rax, [state]
    .if rax == ST_OVER && qword [last_state] != ST_OVER
        sound_noise 250, 60                     ; crash
        sound_slide_then 300, 80, 350, 40
        ...                                     ; a tune for a new record
    .endif
    mov [last_state], rax
endproc
```

The crash is [[sound_noise]] followed by [[sound_slide_then]], so the falling tone plays after the noise. A new record queues four [[sound_tone_then]] notes (C, E, G, high C) after both. [[sound_init]] is called once at start-up; on a machine without sound it returns −1 and every sound call does nothing, so the game needs no special case.

## The autopilot

`game_autopilot` looks at the three moves that are not a U-turn, skips those that would hit a wall or the body right away, and takes the one that ends closest to the food (Manhattan distance, `|dx| + |dy|`, with `neg` and `cmovns` for the absolute values). It is greedy, so it eventually traps itself, which makes it a good test driver: it plays long, varied games and dies in all kinds of ways. Press O to watch it.

## The score file

At startup, `load_best` reads `$HOME/.snake_best` ([[env_get]], [[read_file]], [[parse_udec]]); after a crash with a new record, and also when you quit (Esc or closing the window) with one, `save_best` writes it back with [[sprint]] and [[write_file]]. A missing or unreadable file only means the record starts at 0.

## Crash reports

`main` calls [[crash_report]] right after [[args_init_main]], so a fault in the game prints the file, line and calling procs before the program ends.

## How it is tested

Three command-line modes run without a window:

```text
$ snake --test 7 3000
steps 2656  score 103  length 106  over
$ snake --test 7 100
steps 100  score 6  length 9  playing
$ snake --shot frame.bmp 7 400
saved frame.bmp (score 23)
$ snake --title-shot title.bmp
saved title.bmp (score 0)
```

`--test SEED STEPS` seeds the random generator with SEED ([[rand_seed]]), resets the game and lets the autopilot play up to STEPS steps, then prints the result. With the same seed the game is always the same.

`tests/run.sh` checks the snake four ways ([[Running the Tests]]):

1. it builds (`nkbuild apps/snake`);
2. **the rules match an independent model:** `tests/snake_model.py` is a Python re-implementation of the same game (the same xoshiro256** generator and SplitMix64 seeding, the same food choice, movement, growth, collisions and autopilot). For eight seeds, `snake --test SEED 3000` and the model must print exactly the same line. Any difference in a path, a food position or a collision shows up as a different step count or score;
3. **the picture:** `snake --shot` must write a 768×576 BMP. It draws with the same `draw_frame` into a surface through `SDL_CreateSoftwareRenderer`, so no display is needed (the image at the top of this note was made that way);
4. **the game loop runs:** with `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy` the real windowed mode starts and is still running after one second;
5. **the title screen draws:** `snake --title-shot` must write a picture.

While the game was written, the model comparison caught nothing in the assembly but one mistake in the model itself (it measured the length after removing the tail on the fatal step).

## Ideas for extending it

- **Walls and levels:** mark obstacle cells in `occ` at the start of a level; the collision check already handles them. Draw them in `draw_frame`.
- **Wrap-around edges:** instead of a crash at the border, take the new coordinate modulo `GRID_W` / `GRID_H` in `game_step`.
- **A high-score table:** keep the ten best scores in the score file and list them on the title screen with [[text_draw]].
- **Music:** a short tune of [[sound_tone_then]] notes, queued again whenever [[sound_busy]] reaches 0.
- **Sound files:** replace the generated blips with recorded ones: [[sound_load]] at start-up, [[sound_play]] when eating.
- **A smarter autopilot:** a breadth-first search to the food over `occ`, or follow a Hamiltonian cycle to fill the board.

## See also
- [[game.inc]]: the text and sound macros
- [[Recipe - SDL2 Game Loop]]: the loop structure in a smaller program
- [[sdl2.inc]], [[SDL2 Constants]]
- [[Application - todo]], [[Application - notes]]: the other two applications
- [[Multi-file Projects]]
- [[random.inc]], [[time.inc]], [[proc.inc]]
