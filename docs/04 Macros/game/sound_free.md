---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# sound_free

Release a sound loaded with [[sound_load]].

## Syntax
```nasm
sound_free SOUND
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `SOUND` | a handle from [[sound_load]]; 0 is allowed and does nothing | register, `qword [mem]` |

## Result
The samples and the handle go back to the heap. The handle must not be used again.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[sound_load#Example]]:
```nasm
    .while 1
        sound_busy
        .break rax == 0
        invoke SDL_Delay, 50
    .endw
    sound_free rbx
```

## Notes
- Freeing a sound that is still playing is safe: SDL plays its own copy from the queue.
- Freeing the same handle twice stops the program with the heap's double-free message ([[mem_free]]).

## Under the hood
`ccall nk_sound_free, SOUND`: two [[mem_free]] calls.

## See also
- [[sound_load]], [[sound_play]]
- [[game.inc]]
