---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_noise

Play white noise that fades out to silence: explosions, crashes, hits. It interrupts whatever is playing.

## Syntax
```nasm
sound_noise MS [, VOL]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MS` | length in milliseconds | register, immediate, `qword [mem]` |
| `VOL` | starting volume 0–100, default 50 | register, immediate, `qword [mem]` |

## Result
Random samples whose loudness falls in a straight line from `VOL` to 0 over `MS`. The queue is cleared first. Nothing without an audio device.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
Snake's crash: the noise first, then a falling tone queued after it.
```nasm
        sound_noise 250, 60                     ; crash
        sound_slide_then 300, 80, 350, 40
```
In [[sound_tone#Example]], `sound_noise_then 250, 80` measured a peak of 23026 in its first 25 ms and 2273 in its last 20 ms: the fade.

## Notes
- The noise comes from its own xorshift generator inside the library, not from [[rand]], so sound effects never change the sequence of a seeded game.

## Under the hood
`ccall nk_sound_noise, MS, VOL, 0`.

## See also
- [[sound_noise_then]], [[sound_slide]], [[sound_tone]]
- [[game.inc]]
