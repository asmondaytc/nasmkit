---
tags: [macro, layer/time]
layer: "[[time.inc]]"
---
# sleep_ms

Pause the program for a number of milliseconds.

## Syntax
```nasm
sleep_ms MS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MS` | milliseconds to sleep | register, immediate, `qword [mem]` |

## Result
- `rax` = 0 after the full time has passed.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
    sleep_ms 250                ; a quarter of a second
```
Measured with [[time_mono]] in the [[time_now]] example: `sleep_ms 250 took 250 ms`.

## Notes
- If a signal interrupts the sleep (and the program is not stopped by it), the sleep continues for the time that was left, so the total is still `MS`.
- The kernel may oversleep by a fraction of a millisecond; it never undersleeps.
- In a GTK or SDL program do not sleep in a callback: it freezes the window. Use `g_timeout_add` (GTK) or `SDL_Delay` in the frame loop.

## Under the hood
`nanosleep(&req, &rem)` with `req = {MS / 1000, (MS % 1000) * 1 000 000}`, repeated with the remaining time on `-EINTR`. See [[sys_nanosleep]].

## See also
- [[time_mono]], [[Recipe - Measure Time and Sleep]]
