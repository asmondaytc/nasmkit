---
tags: [macro, layer/time]
layer: "[[time.inc]]"
---
# time_now

Get the current date and time as Unix time: seconds since 1970-01-01 00:00:00 UTC, plus the nanoseconds within that second.

## Syntax
```nasm
time_now
```

## Parameters
None.

## Result
- `rax` = whole seconds since the Unix epoch (UTC).
- `rdx` = nanoseconds, 0 … 999 999 999.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; clock.asm - the date now, and how long a sleep took
%include "time.inc"
%include "fmt.inc"

section .bss
buf:    resb 32
tm:     resb Tm_size

section .text
global _start
_start:
    time_now
    mov rbx, rax                ; seconds since 1970 (UTC)
    time_format buf, 32, rbx
    print "now (UTC): %s\n", buf
    time_split rbx, tm
    print "year %d, day %d of the year, weekday %d\n", qword [tm + Tm.year], qword [tm + Tm.yearday], qword [tm + Tm.weekday]
    time_mono
    mov r12, rax
    sleep_ms 250
    time_mono
    sub rax, r12                ; nanoseconds
    xor edx, edx
    mov ecx, 1000000
    div rcx
    print "sleep_ms 250 took %d ms\n", rax
    sys_exit 0
```
```text
now (UTC): 2026-12-16 03:43:14
year 2026, day 349 of the year, weekday 3
sleep_ms 250 took 250 ms
```

## Notes
- This is the wall clock (`CLOCK_REALTIME`): it can jump when the system time is set or adjusted. To **measure** how long something takes, use [[time_mono]].
- Turn it into a readable date with [[time_format]] or into fields with [[time_split]]. Both work in UTC; there is no time-zone support.
- Save `rax` before printing: [[print]] overwrites `rax` and `rdx` (the example keeps the seconds in `rbx`).

## Under the hood
`clock_gettime(CLOCK_REALTIME, &ts)`; `rax = ts.tv_sec`, `rdx = ts.tv_nsec`. See [[sys_clock_gettime]].

## See also
- [[time_mono]], [[time_format]], [[time_split]], [[time.inc]]
- [[Recipe - Measure Time and Sleep]]
