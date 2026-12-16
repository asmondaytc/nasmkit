---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_busy

How much sound is still waiting to be played, in milliseconds.

## Syntax
```nasm
sound_busy
```

## Parameters
None.

## Result
- `rax` = milliseconds of sound in the device's queue; 0 when it has all played.
- 0 without an audio device.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[sound_tone#Example]]: queue a sequence, then wait for it to finish before the program ends (a program that exits at once would cut the sound off).
```nasm
    sound_busy
    print "queued: %d ms\n", rax
    .while 1                            ; wait until everything has played
        sound_busy
        .break rax == 0
        invoke SDL_Delay, 50
    .endw
```
```text
queued: 1000 ms
done
```
(150 + 150 + 150 + 300 + 250 = 1000 ms.)

## Notes
- The figure counts what is waiting in SDL's queue; the few milliseconds already handed to the sound card are not included.
- A game can use it to avoid piling up sounds: `sound_busy` and only start a new effect when it is small.

## Under the hood
`ccall nk_sound_busy`: `SDL_GetQueuedAudioSize`, converted from bytes to milliseconds.

## See also
- [[sound_tone_then]], [[sound_play_then]]
- [[game.inc]]
