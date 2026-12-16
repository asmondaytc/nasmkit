---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_slide_then

[[sound_slide]] **after** the sound already queued.

## Syntax
```nasm
sound_slide_then F1, F2, MS [, VOL]
```

## Parameters
As for [[sound_slide]].

## Result
The sliding tone is appended to the queue. Without an audio device: nothing.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
Breakout's game over: a noise burst, then a long falling tone.
```nasm
        sound_noise 300, 60
        sound_slide_then 400, 60, 600, 40
```
And in [[sound_tone#Example]], `sound_slide_then 880, 220, 300` follows a three-note tune (measured: about 840 Hz at the start, 260 Hz at the end).

## Under the hood
`ccall nk_sound_slide, F1, F2, MS, VOL, 1`.

## See also
- [[sound_slide]], [[sound_tone_then]]
- [[game.inc]]
