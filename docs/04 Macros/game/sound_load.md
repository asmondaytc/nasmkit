---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_load

Load a WAV file and convert it, once, into the format the sound device plays. Returns a handle for [[sound_play]].

## Syntax
```nasm
sound_load FILE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FILE` | path of a `.wav` file | literal (`"ping.wav"`), label, register |

## Result
- `rax` = a sound handle, or **0** if the file is missing or not a WAV SDL can read.
- The handle points to two qwords: the converted samples and their number. Release it with [[sound_free]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; wav.asm - load a WAV file once, play it twice
%include "proc.inc"
%include "game.inc"
%include "fmt.inc"

section .text
global main

proc main
    uses rbx
    sound_init
    sound_load "ping.wav"           ; 0.3 s, stereo, 22050 Hz
    .if rax == 0
        print "cannot load ping.wav\n"
        return 1
    .endif
    mov rbx, rax
    print "converted to %d samples (44100 Hz mono)\n", qword [rbx + 8]
    sound_play rbx
    sound_play_then rbx             ; again, after the first
    sound_busy
    print "queued: %d ms\n", rax
    .while 1
        sound_busy
        .break rax == 0
        invoke SDL_Delay, 50
    .endw
    sound_free rbx
    sound_load "missing.wav"
    print "a missing file gives %d\n", rax
    return 0
endproc
```
`ping.wav` here is 0.3 s of a 660 Hz tone, stereo, 22050 Hz (written with Python's `wave` module).
```text
$ ./build/wav
converted to 13230 samples (44100 Hz mono)
queued: 600 ms
a missing file gives 0
```
0.3 s at 44100 Hz is 13230 samples. Recorded with the disk audio driver, the playback measures 661 Hz.

## Notes
- **Any format SDL reads** (8/16/32-bit, float, any rate, mono or stereo) is converted to 44100 Hz 16-bit mono here, so playing it later costs nothing.
- Stereo becomes mono by averaging the channels: a file with sound only on the left plays at half the volume (the example's 9000-high left channel came out at about 4500).
- Works before [[sound_init]] and without an audio device; playing then does nothing.
- Load sounds once at start-up, not every time they play.

## Under the hood
`ccall nk_sound_load, FILE`: `SDL_RWFromFile` + `SDL_LoadWAV_RW`, then an `SDL_AudioStream` from the file's format to the device format (`SDL_AudioStreamPut`, `Flush`, `Get`); the result goes into a [[mem_alloc]] block.

## See also
- [[sound_play]], [[sound_play_then]], [[sound_free]]
- [[game.inc]]
