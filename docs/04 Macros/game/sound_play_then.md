---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_play_then

Play a loaded sound **after** the sound already queued.

## Syntax
```nasm
sound_play_then SOUND
```

## Parameters
As for [[sound_play]].

## Result
The sound is appended to the queue. Nothing without an audio device or with a 0 handle.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
In [[sound_load#Example]], `sound_play rbx` then `sound_play_then rbx` plays the 0.3 s sound twice in a row: [[sound_busy]] reports 600 ms queued.

## Under the hood
`ccall nk_sound_play, SOUND, 1`.

## See also
- [[sound_play]], [[sound_tone_then]]
- [[game.inc]]
