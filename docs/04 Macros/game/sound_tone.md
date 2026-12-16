---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_tone

Play a beep: a square wave of one pitch. It **interrupts** whatever sound is playing.

## Syntax
```nasm
sound_tone FREQ, MS [, VOL]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FREQ` | pitch in Hz (440 = the A above middle C) | register, immediate, `qword [mem]` |
| `MS` | length in milliseconds | register, immediate, `qword [mem]` |
| `VOL` | volume 0–100 (higher values count as 100). **Default 50** | register, immediate, `qword [mem]` |

## Result
The sound starts at once; earlier queued sound is dropped. Nothing happens without an audio device ([[sound_init]] returned −1) or when `MS` is 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; beeps.asm - generated sounds: a short tune, a slide and a crash
%include "proc.inc"
%include "game.inc"
%include "fmt.inc"

section .text
global main

proc main
    sound_init
    .if rax != 0
        print "no audio device: the program stays silent\n"
    .endif
    sound_tone 523, 150                 ; C, interrupting anything playing
    sound_tone_then 659, 150            ; E, after it
    sound_tone_then 784, 150            ; G
    sound_slide_then 880, 220, 300      ; a falling "power down"
    sound_noise_then 250, 80            ; a crash, fading out
    sound_busy
    print "queued: %d ms\n", rax
    .while 1                            ; wait until everything has played
        sound_busy
        .break rax == 0
        invoke SDL_Delay, 50
    .endw
    print "done\n"
    return 0
endproc
```
```text
$ ./build/beeps
queued: 1000 ms
done
```
Recorded with SDL's disk audio driver (`SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=out.raw`) and measured (pitch from zero crossings, peak sample value):

| Part | Pitch | Peak |
|---|---|---|
| `sound_tone 523, 150` | 523 Hz | 15000 |
| `sound_tone_then 659, 150` | 659 Hz | 15000 |
| `sound_tone_then 784, 150` | 782 Hz | 15000 |
| `sound_slide_then 880, 220, 300`, first 25 ms | about 840 Hz | 15000 |
| the same, last 25 ms | about 260 Hz | 15000 |
| `sound_noise_then 250, 80`, start / end | noise | 23026 / 2273 |

## Notes
- **Interrupt or queue:** `sound_tone` clears the queue first, which is what game effects want (a new "blip" should not wait for the last one). [[sound_tone_then]] plays after what is queued: use it for tunes.
- Volume 50 gives a peak of 15000 out of 32767; 100 gives 30000.
- Each sound fades in over 1 ms and out over the last 5 ms, so it starts and stops without a click.
- Musical notes: C5 523, E5 659, G5 784, C6 1047 Hz; each octave doubles the frequency.

## Under the hood
`ccall nk_sound_tone, FREQ, MS, VOL, 0`, which is [[sound_slide]] with the same start and end pitch. The samples are made into a heap block, queued with `SDL_QueueAudio`, and the block is freed (SDL keeps its own copy).

## See also
- [[sound_tone_then]], [[sound_slide]], [[sound_noise]]
- [[sound_busy]]
- [[game.inc#Sound]]
