---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_tone_then

Play a beep **after** the sound already queued: [[sound_tone]] for tunes and sequences.

## Syntax
```nasm
sound_tone_then FREQ, MS [, VOL]
```

## Parameters
As for [[sound_tone]]: pitch in Hz, length in ms, volume 0–100 (default 50).

## Result
The tone is appended to the device's queue; it starts when everything before it has played. Without an audio device: nothing.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
The "new record" tune in Snake, played after the crash sound:
```nasm
        sound_noise 250, 60                     ; crash
        sound_slide_then 300, 80, 350, 40
        mov rcx, [score]
        .if rcx > 0 && rcx >= [best]
            sound_tone_then 523, 110, 40        ; a new record: C E G C
            sound_tone_then 659, 110, 40
            sound_tone_then 784, 110, 40
            sound_tone_then 1047, 250, 40
        .endif
```
A complete program with a tune is in [[sound_tone#Example]]: `sound_tone 523, 150` followed by `sound_tone_then 659, 150` and `sound_tone_then 784, 150` plays C, E, G one after the other (measured 523, 659 and 782 Hz).

## Notes
- The queue has no length limit; [[sound_busy]] tells how many milliseconds are still waiting.
- A plain [[sound_tone]], [[sound_slide]], [[sound_noise]] or [[sound_play]] later in the program clears the queue, tune included.

## Under the hood
`ccall nk_sound_tone, FREQ, MS, VOL, 1` (1 = append).

## See also
- [[sound_tone]], [[sound_slide_then]], [[sound_noise_then]], [[sound_play_then]]
- [[game.inc]]
