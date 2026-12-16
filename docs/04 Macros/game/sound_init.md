---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_init

Open the audio device so the other sound macros can play. Call it once, after `SDL_Init`.

## Syntax
```nasm
sound_init
```

## Parameters
None.

## Result
- `rax` = 0: sound works.
- `rax` = −1: no audio (no sound card, no sound server, or `SDL_AUDIODRIVER` names a driver that is not there). **Every other sound macro then does nothing**, so a game can carry on silently without testing anything.
- Calling it again after success returns 0 and changes nothing.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[sound_tone#Example]]:
```nasm
    sound_init
    .if rax != 0
        print "no audio device: the program stays silent\n"
    .endif
```
Run with a driver that does not exist:
```text
$ SDL_AUDIODRIVER=nosuchdriver ./build/beeps
no audio device: the program stays silent
queued: 0 ms
done
```

## Notes
- It starts SDL's audio subsystem itself (`SDL_InitSubSystem(SDL_INIT_AUDIO)`), so `SDL_Init` does not need `SDL_INIT_AUDIO`.
- The device plays 44100 Hz, 16-bit, mono. If the hardware wants something else (it usually wants stereo), SDL converts on the fly.
- **Testing without speakers:** SDL's *disk* driver writes everything that would be played to a file of raw stereo 16-bit samples: `SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=out.raw ./build/game`. `make test` checks the generated sounds that way. `SDL_AUDIODRIVER=dummy` plays into nothing.
- [[sound_load]] works before `sound_init`, and also when it failed.

## Under the hood
`ccall nk_sound_init`: `SDL_InitSubSystem`, then `SDL_OpenAudioDevice` with no callback (sounds are queued with `SDL_QueueAudio`), then `SDL_PauseAudioDevice(dev, 0)` to start playing.

## See also
- [[sound_tone]], [[sound_load]]
- [[game.inc#Sound]]
