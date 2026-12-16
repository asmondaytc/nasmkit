---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_nanosleep

Pause the program for a given time, with nanosecond resolution.

**Syscall:** number 35 (`SYS_nanosleep`) · `man 2 nanosleep` · `int nanosleep(const struct timespec *req, struct timespec *rem);`

## Syntax
```nasm
sys_nanosleep REQ, REM
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `REQ` | address of a `struct timespec` with the time to sleep | label, register |
| `REM` | address of a `struct timespec` that receives the time left if a signal interrupts the sleep, or 0 | label, register, 0 |

### struct timespec (16 bytes)
| Offset | Size | Field | Meaning |
|---|---|---|---|
| 0 | 8 | `tv_sec` | whole seconds |
| 8 | 8 | `tv_nsec` | nanoseconds, **0 to 999 999 999** |

Both fields are 64-bit: declare them with `dq`. 1.5 s is `dq 1, 500000000`.

## Result
- `rax` = 0 after the full time has passed.
- `rax` = `-EINTR` (4) if a signal handler interrupted the sleep; `REM` then holds the time left.
- `rax` = `-EINVAL` (22) if `tv_nsec` is out of range or `tv_sec` is negative; `-EFAULT` (14) for a bad address. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .data
delay:                          ; struct timespec (16 bytes)
    dq 1                        ;  +0 tv_sec
    dq 500000000                ;  +8 tv_nsec (0 .. 999999999)

section .text
global _start
_start:
    print_lit "sleeping 1.5 s ... "
    sys_nanosleep delay, 0      ; rem = 0: don't report time left
    or_die "nanosleep"
    print_lit "done", 10
    sys_exit 0
```
```text
sleeping 1.5 s ... done
```
(`time` reports 1.501 s)

## Notes
- **`tv_nsec` must be below one billion.** 2.5 s is `dq 2, 500000000`, not `dq 0, 2500000000`, which fails with `-EINVAL`.
- **`dd` fields are wrong:** each field is 8 bytes. With `dd 1, 500000000` both numbers land in the 8-byte `tv_sec` field and `tv_nsec` is read from whatever follows.
- The sleep lasts at least the requested time; it can be slightly longer because of scheduling.
- To resume after `-EINTR`, call again with `REM` as the new request. Programs without signal handlers never see `-EINTR`.
- For fixed-rate loops (games, animation), sleeping a fixed time drifts. Measure with [[sys_clock_gettime]] and sleep only the remainder. See [[Recipe - Measure Time and Sleep]].
- For "wait for input or a timeout", use [[sys_poll]] instead.

## Under the hood
```nasm
    ; sys_nanosleep delay, 0  expands to:
    sys SYS_nanosleep, delay, 0
```

## See also
- [[sys_clock_gettime]]: read a clock
- [[sys_poll]]: sleep until input arrives
- [[Time and Poll Constants]]
- [[Recipe - Measure Time and Sleep]]
