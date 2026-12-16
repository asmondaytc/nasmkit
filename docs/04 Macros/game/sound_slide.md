---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_slide

Play a square wave whose pitch moves steadily from one frequency to another: rising for "power up" or "eat", falling for "lose". It interrupts whatever is playing.

## Syntax
```nasm
sound_slide F1, F2, MS [, VOL]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `F1` | starting pitch in Hz | register, immediate, `qword [mem]` |
| `F2` | final pitch in Hz (lower than `F1` = falling) | register, immediate, `qword [mem]` |
| `MS` | length in milliseconds | register, immediate, `qword [mem]` |
| `VOL` | volume 0–100, default 50 | register, immediate, `qword [mem]` |

## Result
The pitch changes linearly from `F1` to `F2` over `MS` milliseconds. The queue is cleared first. Nothing without an audio device.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
Snake's sounds: a short rise when it eats, a falling tone after the crash.
```nasm
        sound_slide 520, 880, 70, 40            ; ate: a rising blip
        ...
        sound_slide_then 300, 80, 350, 40       ; after the crash noise
```
Measured in the program in [[sound_tone#Example]], `sound_slide_then 880, 220, 300` starts at about 840 Hz in its first 25 ms and ends at about 260 Hz in its last 25 ms (each figure is the average over that stretch, so a little inside the end points).

## Notes
- `sound_slide F, F, MS` is a plain tone; [[sound_tone]] is exactly that.
- The pitch moves in equal steps of frequency per sample (linear in Hz). Ears hear pitch on a log scale, so a long slide seems to slow down towards the high end.

## Under the hood
`ccall nk_sound_slide, F1, F2, MS, VOL, 0`. A 32-bit phase advances by `f × 2³² / 44100` per sample; the top bit of the phase picks +volume or −volume (a square wave), and the step itself changes by a fixed amount every sample. See [[game.inc#How the sounds are made]].

## See also
- [[sound_slide_then]], [[sound_tone]], [[sound_noise]]
- [[game.inc]]
