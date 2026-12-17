---
tags: [layer]
---
# time.inc

Clocks, sleeping and dates, without libc.

```nasm
%include "time.inc"
    time_now                 ; rax = seconds since 1970 (UTC)
    time_format buf, 32, rax ; "2026-12-16 03:43:14"
```

## When to use it
- Time stamps in logs and files ([[time_now]], [[time_format]]).
- Measuring durations ([[time_mono]]).
- Waiting ([[sleep_ms]]).
- Dates: weekday, day of the year ([[time_split]]).

## What it includes
- [[syscalls.inc]]. Routines in `lib/time.asm`; [[time_format]] also pulls in the formatter (`lib/fmt.asm`).

## Macros
| Macro | What it does |
|---|---|
| [[time_now]] | `rax` = seconds since 1970 UTC, `rdx` = nanoseconds |
| [[time_mono]] | `rax` = monotonic nanoseconds, for durations |
| [[sleep_ms]] `MS` | sleep |
| [[time_format]] `BUF, SIZE, SECONDS` | `YYYY-MM-DD HH:MM:SS` (UTC) |
| [[time_split]] `SECONDS, TM` | fields into a `Tm` struct |

## The Tm struct
```nasm
struc Tm
  .year:    resq 1
  .month:   resq 1      ; 1-12
  .day:     resq 1      ; 1-31
  .hour:    resq 1
  .minute:  resq 1
  .second:  resq 1
  .weekday: resq 1      ; 0 = Sunday
  .yearday: resq 1      ; 0-365
endstruc
```

## Minimal program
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
- Everything is UTC: there is no time-zone database support.
- The test suite checks [[time_format]] and [[time_split]] against Python's `datetime` on 313 dates every run: 300 random ones from year 1 to 9999 (100 of them before 1970) and edge cases such as leap days and 2100.

## See also
- [[Recipe - Measure Time and Sleep]]
- [[sys_clock_gettime]], [[sys_nanosleep]]: the system calls underneath
