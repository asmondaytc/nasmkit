---
tags: [layer]
file: include/game.inc
---
# game.inc

Text and sound for SDL2 games: a built-in 5×7 pixel font drawn with the renderer, and sound effects that are generated on the fly (beeps, slides, noise) or loaded from WAV files. SDL itself has neither text drawing nor simple sound effects; this layer adds both without any extra library.

```nasm
%include "game.inc"            ; brings in sdl2.inc too
global main
```

## When to use it
- Any [[sdl2.inc]] program that shows a score, a title or a message in the window.
- Sound effects for games: a blip when something is eaten, a crash, a short tune.
- Not for long music or several sounds mixed together: one sound plays at a time (see [[#Interrupt or queue]]).

## What it includes
- [[sdl2.inc]] (and through it [[ccall.inc]] and [[syscalls.inc]]).
- The runtime is `lib/game.asm` and `lib/font5x7.asm` in `libnasmkit.a`; it uses [[heap.inc]] for its buffers.

## Linking
- The program defines **`global main`** (SDL programs link with the C library).
- `nkbuild` sees `%include "game.inc"` and links SDL2, exactly as for `sdl2.inc` ([[Building with nkbuild#Linking rules]]).

## Macros
| Macro | What it does |
|---|---|
| [[text_draw]] `REN, X, Y, SCALE, STR` | text with its left edge at X; `rax` = width |
| [[text_center]] `REN, X, Y, SCALE, STR` | every line centred on X |
| [[text_width]] `STR, SCALE` | `rax` = width of the longest line, nothing drawn |
| [[sound_init]] | open the audio device; `rax` = 0, or −1 without one |
| [[sound_tone]] `FREQ, MS [, VOL]` | a beep, interrupting what plays |
| [[sound_tone_then]] `FREQ, MS [, VOL]` | a beep after what is queued |
| [[sound_slide]] `F1, F2, MS [, VOL]` | pitch moving from F1 to F2 |
| [[sound_slide_then]] `F1, F2, MS [, VOL]` | the same, queued |
| [[sound_noise]] `MS [, VOL]` | noise fading out |
| [[sound_noise_then]] `MS [, VOL]` | the same, queued |
| [[sound_load]] `FILE` | `rax` = a WAV file converted for playing (0 if unreadable) |
| [[sound_play]] `SOUND` | play it, interrupting |
| [[sound_play_then]] `SOUND` | play it after what is queued |
| [[sound_free]] `SOUND` | release it |
| [[sound_busy]] | `rax` = ms still queued |

All of them clobber rax, rcx, rdx, rsi, rdi, r8–r11 and the `xmm` registers (they call C functions); rbx, rbp and r12–r15 survive.

## The font

![every character of the font](../attachments/font5x7.png)

All 95 printable ASCII characters, 5 pixels wide and 7 high, with 1 pixel between characters and 2 between lines. At `SCALE` s a character is drawn in a `6s × 9s` cell. A text is drawn in the renderer's current colour, so call `SDL_SetRenderDrawColor` first:

![text_draw and text_center at scales 6, 3 and 2](../attachments/game-text.png)

(The program that drew this is in [[text_draw#Example]].)

**How the font is made.** The glyphs are pictures in `tools/mkfont.py`, one per character, written as text:

```text
g('A', ".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#")
```

The script turns them into `lib/font5x7.asm`: 7 bytes per character, one per row, bit 4 = the leftmost column. To change a letter, edit its picture and regenerate:

```sh
python3 tools/mkfont.py > lib/font5x7.asm         # then: make lib
python3 tools/mkfont.py --preview font.png        # a picture of every glyph
```

Lower-case letters with a tail (`g`, `j`, `p`, `q`, `y`) sit one row lower instead of reaching below the line, since a 7-row cell has no room for descenders.

**How it is drawn.** Each row of a glyph is split into runs of lit pixels, and each run is one `SDL_RenderFillRect`. An "E" costs 7 rectangles, a line of text a few dozen: cheap enough to redraw the score every frame.

## Sound

[[sound_init]] opens one SDL audio device: 44100 samples per second, 16-bit, mono, with no callback. Every sound is computed in full into a buffer when it is asked for and handed to SDL with `SDL_QueueAudio`; SDL plays the queue in the background. Without an audio device `sound_init` returns −1 and all the other sound macros return at once, so a game needs no special case for machines without sound.

### Interrupt or queue
The plain macros ([[sound_tone]], [[sound_slide]], [[sound_noise]], [[sound_play]]) **clear the queue** first and start the new sound at once: a new effect cuts off the old one, which is right for games (the "brick" sound must not wait behind the previous brick). The `_then` forms **append**: use them for a tune, or for a sound that should follow another (a crash, then a falling tone).

There is no mixing: two effects never play at the same time.

### How the sounds are made
- **Tones and slides** are square waves. A 32-bit *phase* goes up by `frequency × 2³² / 44100` every sample and wraps around once per period; while its top bit is 0 the sample is +volume, while it is 1 it is −volume. For a slide the step itself changes by the same amount every sample, so the frequency moves in a straight line from the first pitch to the second.
- **Noise** is random samples from a small xorshift generator, scaled by a volume that falls in a straight line to 0.
- **Fades:** every tone fades in over 1 ms and out over its last 5 ms. A wave that starts or stops suddenly clicks.
- **Volume** 0–100 maps to a peak of 0–30000 (out of 32767); the default 50 gives 15000.

### WAV files
[[sound_load]] reads any WAV file SDL understands and converts it once, with an `SDL_AudioStream`, to the device's 44100 Hz mono 16-bit format. Playing it later is only a copy into the queue. Stereo files are averaged into mono.

### Testing sound without speakers
SDL's disk driver writes everything that would be played into a file of raw samples (16-bit, stereo, 44100 Hz):

```sh
SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=out.raw ./build/game
```

`make test` runs `tests/game_test.asm` this way and checks the recording: the 440 Hz tone, a slide that falls, a noise that fades, and the length of a converted WAV ([[Running the Tests]]). `SDL_AUDIODRIVER=dummy` plays into nothing, for running games in tests.

## A complete program
Text and a sound in a window: press any key for a beep, Esc or the close button to quit.

```nasm
; beep_window.asm - text and sound in an SDL window
%include "proc.inc"
%include "game.inc"
%include "fmt.inc"

section .bss
window:   resq 1
renderer: resq 1
event:    resb SDL_EVENT_SIZE
presses:  resq 1
line:     resb 64

section .text
global main

proc main
    uses rbx
    invoke SDL_Init, SDL_INIT_VIDEO
    invoke SDL_CreateWindow, "beep", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 480, 200, SDL_WINDOW_SHOWN
    mov [window], rax
    invoke SDL_CreateRenderer, qword [window], -1, SDL_RENDERER_PRESENTVSYNC
    mov [renderer], rax
    sound_init
    .while 1
        invoke SDL_PollEvent, event
        .if eax != 0
            mov eax, [event + ev_type]
            .break eax == SDL_QUIT
            .if eax == SDL_KEYDOWN
                .break dword [event + ev_key_sym] == SDLK_ESCAPE
                inc qword [presses]
                sound_slide 440, 880, 80
            .endif
            .continue
        .endif
        invoke SDL_SetRenderDrawColor, qword [renderer], 16, 18, 28, 255
        invoke SDL_RenderClear, qword [renderer]
        invoke SDL_SetRenderDrawColor, qword [renderer], 143, 212, 0, 255
        text_center qword [renderer], 240, 50, 5, "PRESS A KEY"
        sprint line, 64, "%d presses", qword [presses]
        invoke SDL_SetRenderDrawColor, qword [renderer], 200, 200, 200, 255
        text_center qword [renderer], 240, 130, 2, line
        invoke SDL_RenderPresent, qword [renderer]
    .endw
    invoke SDL_Quit
    return 0
endproc
```

It builds with `nkbuild beep_window.asm`; under the dummy video and audio drivers (`SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy`) it runs its loop until stopped. The games use the same pattern at full size: [[Application - snake]], [[Application - breakout]].

## Notes
- **Set the draw colour before text.** The text macros take no colour; whatever `SDL_SetRenderDrawColor` set last is used (alpha included, with `SDL_BLENDMODE_BLEND`).
- **Numbers on screen:** [[sprint]] into a buffer, then [[text_draw]] the buffer.
- **Keep the game rules free of SDL**, as both games do: let the rules count events (bricks hit, food eaten) and have the main loop turn new counts into sounds once per frame. The rules then still run in the headless test modes.
- **A program that exits right after queuing a sound cuts it off.** Wait with [[sound_busy]] first.

## See also
- [[sdl2.inc]]: windows, rendering, events
- [[Recipe - SDL2 Game Loop]]
- [[Application - snake]], [[Application - breakout]]
- [[libnasmkit Routines#nk_text_draw]]
