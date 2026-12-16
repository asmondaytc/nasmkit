---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_noise_then

[[sound_noise]] **after** the sound already queued.

## Syntax
```nasm
sound_noise_then MS [, VOL]
```

## Parameters
As for [[sound_noise]].

## Result
The fading noise is appended to the queue. Without an audio device: nothing.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[sound_tone#Example]], the end of the sequence: after the falling tone, a 250 ms crash.
```nasm
    sound_slide_then 880, 220, 300      ; a falling "power down"
    sound_noise_then 250, 80            ; a crash, fading out
```

## Under the hood
`ccall nk_sound_noise, MS, VOL, 1`.

## See also
- [[sound_noise]], [[sound_tone_then]]
- [[game.inc]]
