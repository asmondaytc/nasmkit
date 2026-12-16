---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_play

Play a sound loaded with [[sound_load]], **interrupting** whatever is playing.

## Syntax
```nasm
sound_play SOUND
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `SOUND` | a handle from [[sound_load]] (0 is allowed and plays nothing) | register, `qword [mem]` |

## Result
The queue is cleared and the sound starts. Nothing without an audio device or with a 0 handle.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[sound_load#Example]]:
```nasm
    sound_play rbx
    sound_play_then rbx             ; again, after the first
    sound_busy
    print "queued: %d ms\n", rax
```
```text
queued: 600 ms
```

## Notes
- The same handle can be played any number of times; the samples are copied into SDL's queue each time.
- Because a failed [[sound_load]] gives 0 and `sound_play 0` does nothing, a missing sound file only means silence.

## Under the hood
`ccall nk_sound_play, SOUND, 0`.

## See also
- [[sound_play_then]], [[sound_load]], [[sound_free]]
- [[game.inc]]
