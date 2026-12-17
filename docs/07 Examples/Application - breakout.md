---
tags: [example, application, sdl2, game]
---
# Application - breakout

Breakout in assembly: a paddle, a ball and a wall of bricks, in an [[sdl2.inc]] window. Where [[Application - snake|Snake]] moves on a grid, Breakout needs continuous physics: the ball's position and velocity are doubles, compared with the `f<`/`f>` conditions of [[if]]. It is a three-file [[Multi-file Projects|project]] in `apps/breakout`, about 1080 lines, with a title screen, messages drawn in the window and sound effects from [[game.inc]].

![Breakout after 2500 steps with seed 4](../attachments/breakout.png)

(A real frame, drawn without a window by `breakout --shot`: score 48 in the top left, level 1 in the middle, three lives on the right; the ball has carved a tunnel through the wall.)

## Playing

| Key | Does |
|---|---|
| Left / Right, A / D, or the mouse | move the paddle |
| Space or Enter | start (on the title screen) |
| Space (or a mouse click) | serve the ball; after the game is over, start a new one; continue when paused |
| P | pause / continue |
| O | autopilot on / off; on the title screen it starts a game on autopilot |
| Esc | quit |

Each brick row is worth points (top to bottom: 7, 7, 5, 5, 3, 1). Clearing the wall starts the next level with a different layout (full wall, checkerboard, pyramid, then again) and a faster ball. Three lives. The game opens on a title screen. The score, level and lives are drawn at the top of the window; "LEVEL n", "PAUSED" and "GAME OVER" appear in the middle, and the window title repeats them with a hint. Every bounce, brick, lost ball, cleared level and the end of the game has its own sound.

## Building and running

```sh
nkbuild apps/breakout          # or F7 on any of its files in Lite XL
apps/breakout/build/breakout
```

The test modes run without a window:

| Command | Does |
|---|---|
| `breakout --test SEED STEPS` | play STEPS physics steps with the autopilot; print the result |
| `breakout --check SEED STEPS` | the same, and check the physics after **every** step |
| `breakout --idle SEED STEPS` | the paddle never moves: every ball is lost |
| `breakout --shot FILE SEED STEPS` | autopilot, then draw one frame into FILE (a BMP picture) |
| `breakout --title-shot FILE` | the title screen into FILE |

```text
$ breakout --test 1 30000
steps 30000  score 665  level 3  lives 3  bricks 11
$ breakout --check 1 300000
steps 300000  score 11432  level 46  lives 3  bricks 6
$ breakout --idle 1 100000
steps 900  score 29  level 1  lives 0  bricks 63
$ breakout --bogus
usage: breakout | --test|--check|--idle SEED STEPS | --shot FILE SEED STEPS | --title-shot FILE
```

300000 steps are about 42 minutes of play; the autopilot never misses, so it reaches level 46.

## How it is organised

```text
apps/breakout/
├── nkproject              name = breakout, sources = src/*.asm, include = include
├── include/breakout.inc   sizes, states, and the externs of the two other files
└── src/
    ├── game.asm           rules and physics (no SDL): ball, paddle, bricks, levels, checks
    ├── draw.asm           one frame: bricks, paddle, ball, the score bar (text from game.inc)
    └── main.asm           window, input, timing, title screen, messages, sound, test modes
```

`game.asm` knows nothing about SDL, so the test modes can run the whole game without a display. The header follows the project convention: `extern` for everything shared, included by every file, the defining one too ([[Multi-file Projects]]).

Sizes, from `breakout.inc`: an 800×600 window; 12×6 bricks of 60×20 pixels with 4-pixel gaps; a 100×14 paddle at y = 556; a ball of 12×12 pixels (`BALL_R` = 6, half its size); 120 physics steps per second.

## The ball: doubles

```nasm
section .data
ball_x:    dq 0.0
ball_y:    dq 0.0
ball_vx:   dq 0.0              ; pixels per step
ball_vy:   dq 0.0
paddle_x:  dq 400.0            ; centre of the paddle
speed:     dq 0.0
```

The ball moves by fractions of a pixel, so position and velocity are doubles, kept in memory between calls (every [[invoke]] may change all `xmm` registers: [[Doubles and SSE Registers]]). Comparisons use the double operators of [[if]], for example the side walls:

```nasm
    .if xmm0 f< qword [f_r]             ; x < 6: hit the left wall
        movsd xmm0, [f_r]
        movsd xmm2, [ball_vx]
        andpd xmm2, [abs_mask]          ; move right
        movsd [ball_vx], xmm2
    .elseif xmm0 f> qword [f_w_r]       ; x > 794
        movsd xmm0, [f_w_r]
        movsd xmm2, [ball_vx]
        orpd xmm2, [sign_mask]          ; move left
        movsd [ball_vx], xmm2
    .endif
```

Instead of negating the velocity, the code sets its sign: clearing the sign bit ([[ANDPD|andpd]] with `0x7FFF...`) makes it positive, setting it (`orpd` with `0x8000...`) negative. A ball that is pushed back to the wall this way can never get stuck flipping back and forth.

## The paddle: an angle without trigonometry

Where the ball meets the paddle decides where it goes: the centre sends it straight up, the edges at a steep angle. `rel` is the offset from the paddle's centre divided by its reach, from −1 to 1. The speed must not change, so the vertical part is computed from the horizontal one:

```nasm
; set_velocity(rel) - rel (double bits) in -1..1: share of the speed that
; goes sideways; the rest goes up, so the speed stays the same:
;   vx = speed * rel * 0.85,  vy = -sqrt(speed^2 - vx^2)
proc set_velocity, rel
    movq xmm0, [rel]
    mulsd xmm0, [f_angle]
    mulsd xmm0, [speed]
    movsd [ball_vx], xmm0
    mulsd xmm0, xmm0
    movsd xmm1, [speed]
    mulsd xmm1, xmm1
    subsd xmm1, xmm0
    sqrtsd xmm1, xmm1
    xorpd xmm0, xmm0
    subsd xmm0, xmm1
    movsd [ball_vy], xmm0
endproc
```

[[SQRTSD]] is one instruction; no libm, no sine or cosine. The factor 0.85 keeps the ball from going almost horizontal.

## Steps in two halves: the tunnelling bug

The first version moved the ball by its whole velocity per step and checked bricks once per step. `--check` (below) found the problem: on every seed, somewhere past level 7, the ball's centre ended a step *inside* a brick that was still standing:

```text
physics check 2 failed at step 57015 (ball 402.259170, 161.201651  v 0.023605, -8.099966  level 7)
```

At level 7 the speed is 4.5 + 6 × 0.6 = 8.1 pixels per step. A corner of the ball could get 8 pixels into a brick before the collision was noticed, more than the ball's half-size of 6, and at the seam between two bricks the second one was only handled a step later.

Two changes fixed it:

```nasm
; game_step() - one physics step, done as two half steps: the ball then
; moves at most 4.5 pixels between collision checks, less than its own
; half-size, so it can never get its centre into a brick
proc game_step
    .if qword [state] != ST_PLAY
        return 0
    .endif
    invoke half_step
    .if qword [state] == ST_PLAY
        invoke half_step
    .endif
endproc
```

- **Half steps:** with the speed capped at 9 pixels per step, each half moves at most 4.5 pixels, less than 6, so the centre never reaches a brick before the collision is seen.
- **All bricks at once:** `hit_bricks` tests the ball's four corners and breaks **every** standing brick a corner is in (at a seam, both), then bounces once.

After that, 12 seeds × 300000 checked steps (levels 43 to 49) passed.

## Bricks: which way to bounce

Each corner of the ball's box is turned into a brick column and row with integer division; a corner in a gap between bricks hits nothing. The first brick hit decides the bounce: `bounce_off` measures how far the ball reaches into that brick horizontally (`ox`) and vertically (`oy`), using [[MINSD|minsd]] for the nearer side:

```nasm
    ; ox = min(ball right - left, right - ball left)
    movsd xmm6, xmm0
    addsd xmm6, [f_r]
    subsd xmm6, xmm2
    movsd xmm7, xmm3
    subsd xmm7, xmm0
    addsd xmm7, [f_r]
    minsd xmm6, xmm7                    ; ox
```

The smaller overlap is the side the ball came from: `ox < oy` means it hit the brick's side, so the horizontal velocity turns away from the brick; otherwise the vertical one does. Again by setting the direction, not by flipping it.

## Never the same bounce twice

A perfectly central hit sends the ball straight up; if it comes straight down again onto the centre, the game repeats forever. The autopilot did exactly that at first: the score stopped changing between step 30000 and step 60000. Two small things prevent it:

- Every paddle bounce adds a random ±0.02 to `rel` ([[rand_double]]), so no pattern repeats exactly.
- The autopilot does not follow the ball's centre: after every paddle hit it picks a new spot of the paddle, up to 35 pixels off-centre, to meet the ball with, as a player aims:

```nasm
proc game_autopilot
    mov rax, [paddle_hits]
    .if rax != [aim_hits]               ; a new hit since we last aimed
        mov [aim_hits], rax
        rand_double
        subsd xmm0, [f_half]
        mulsd xmm0, [f_aimspread]       ; -35 .. 35 pixels
        movsd [aim], xmm0
    .endif
    ...
```

## Timing

`main.asm` uses the same fixed-step loop as [[Application - snake#Timing: a fixed step, with a catch-up limit|Snake]]: one physics step every 1/120 s on [[time_mono]], independent of the frame rate, and at most 10 steps of catch-up after a stall. Held keys are read with `SDL_GetKeyboardState` once per step (scancodes 79/80 for the arrows, 4/7 for A/D), so the paddle moves smoothly at 9 pixels per step; mouse motion sets the paddle's position directly.

## Text and sound

The top bar and every message are drawn with [[game.inc]]'s 5×7 pixel font. `draw.asm` formats the numbers with [[sprint]] and draws them with [[text_draw]] / [[text_center]]:

```nasm
    invoke color, 230, 230, 240, 255
    sprint line, 64, "SCORE %d", qword [score]
    text_draw qword [ren], 18, 20, 3, line
    invoke color, 120, 130, 160, 255
    sprint line, 64, "LEVEL %d", qword [level]
    text_center qword [ren], WIN_W / 2, 20, 3, line
```

(An earlier version drew the digits from its own 3×5 bit patterns; the font in `game.inc` replaced it.) `main.asm` adds the messages on top: a title screen, "LEVEL n / SPACE or click to serve" while the ball waits on the paddle, "PAUSED", and "GAME OVER" with the score.

![The title screen](../attachments/breakout-title.png)

*`breakout --title-shot FILE` draws the title screen without a window.*

**Sound effects from event counters.** The rules in `game.asm` stay free of SDL. They only count what happens: `paddle_hits`, `wall_hits`, `brick_hits` (and `brick_row`, the row of the last brick), besides `lives`, `level` and `state`. Once per frame `sounds` in `main.asm` compares them with the values it heard last time (kept by `sync_events`) and plays one effect, the most important first:

| Event | Sound |
|---|---|
| game over | [[sound_noise]] 300 ms, then a long falling [[sound_slide_then]] 400 → 60 Hz |
| a ball lost | [[sound_slide]] 500 → 90 Hz |
| a level cleared | C E G C with [[sound_tone]] and three [[sound_tone_then]] |
| a brick | a 45 ms tone, higher for higher rows: `440 + (5 − row) × 90` Hz (890 Hz for the top row, 440 for the bottom) |
| the paddle | 262 Hz, 40 ms |
| a wall | 196 Hz, 25 ms, quieter |

Because the plain sound macros interrupt the sound that is playing, fast bounces never pile up: each new hit cuts the last one short. The test modes never call `sounds`, so `--check` and the other test results are the same with or without the sound code.

## How it is tested

`breakout --check` calls `game_check` after every step. It returns 0, or the number of the broken rule:

| Code | Rule |
|---|---|
| 1 | the ball is inside the playfield |
| 2 | the ball's centre is not inside a brick that still stands |
| 3 | the score equals the points of the bricks destroyed (counted separately) |
| 4 | `bricks_left` equals the number of standing bricks |

`make test` ([[Running the Tests]]) builds the project, runs `--check` on 3 seeds × 100000 steps, checks that `--idle` ends with `lives 0`, that `--shot` writes an 800×600 BMP and `--title-shot` a title screen, and that the real game loop runs under SDL's dummy video and audio drivers.

## Things worth noticing

- The physics is plain arithmetic on doubles with [[ADDSD|addsd]], [[MULSD|mulsd]], [[SQRTSD|sqrtsd]], [[MINSD|minsd]] and `andpd`/`orpd` for signs; every branch on a double is an [[if]] with `f<`, `f>`, `f<=`, `f>=`.
- Testing found two real problems (the tunnelling, the endless vertical bounce) that playing for a few minutes would not have shown.
- `main` calls [[crash_report]] first, like the other applications.

## Ideas for extending it

- **Tougher bricks:** store a hit count instead of 0/1 in `bricks` and draw them darker.
- **Power-ups:** a falling capsule from some bricks that widens the paddle or adds a ball (the ball would become an array).
- **Spin:** add part of the paddle's own movement to `vx` at a hit.
- **Recorded sounds:** load WAV files with [[sound_load]] at start-up and [[sound_play]] them instead of the generated tones.
- **A high-score table** on the title screen, drawn with [[text_draw]] and saved like Snake's best score.

## See also
- [[Application - snake]]: the grid-based game with the same structure
- [[Recipe - SDL2 Game Loop]]
- [[sdl2.inc]], [[game.inc]], [[if]], [[Doubles and SSE Registers]]
- [[Multi-file Projects]]
