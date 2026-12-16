---
tags: [recipe, layer/syscalls, time]
---
# Recipe - Measure Time and Sleep

**Goal:** read the current time, pause for a while, and measure how long something takes, with system calls only.

| To | Use |
|---|---|
| get the date and time (seconds since 1970-01-01 UTC) | [[sys_clock_gettime]] `CLOCK_REALTIME, ts` |
| measure an interval | [[sys_clock_gettime]] `CLOCK_MONOTONIC, ts`, twice |
| sleep | [[sys_nanosleep]] `req, rem` |
| microsecond wall-clock time, older API | [[sys_gettimeofday]] `tv, 0` |

## The program

```nasm
; timing.asm - read clocks, sleep, measure elapsed time
%include "io.inc"

struc timespec                  ; struct timespec from <time.h>
  .tv_sec:  resq 1              ; seconds
  .tv_nsec: resq 1              ; nanoseconds, 0 .. 999 999 999
endstruc

section .data
nap: istruc timespec            ; 0.25 s
       at timespec.tv_sec,  dq 0
       at timespec.tv_nsec, dq 250000000
     iend

section .bss
now:   resb timespec_size
t0:    resb timespec_size
t1:    resb timespec_size

section .text
global _start
_start:
    ; wall-clock time: seconds since 1970-01-01 UTC
    sys_clock_gettime CLOCK_REALTIME, now
    print_lit "seconds since the epoch: "
    print_udec qword [now + timespec.tv_sec]
    print_nl

    ; measure a sleep with the monotonic clock (never jumps backwards)
    sys_clock_gettime CLOCK_MONOTONIC, t0
    sys_nanosleep nap, 0                ; rem = 0: don't care if interrupted
    sys_clock_gettime CLOCK_MONOTONIC, t1
    lea rdi, [t0]
    lea rsi, [t1]
    call elapsed_ns
    mov rbx, rax
    print_lit "slept 250 ms, measured "
    print_udec rbx
    print_lit " ns = "
    mov rax, rbx
    xor edx, edx
    mov ecx, 1000000
    div rcx                             ; rax = whole ms, rdx = remainder in ns
    mov r12, rdx
    print_udec rax
    print_lit " ms + "
    print_udec r12
    print_lit " ns", 10

    ; time a loop of 100 million iterations
    sys_clock_gettime CLOCK_MONOTONIC, t0
    mov ecx, 100000000
.spin:
    dec ecx
    jnz .spin
    sys_clock_gettime CLOCK_MONOTONIC, t1
    lea rdi, [t0]
    lea rsi, [t1]
    call elapsed_ns
    xor edx, edx
    mov ecx, 1000
    div rcx                             ; microseconds
    mov rbx, rax
    print_lit "100M-iteration loop took "
    print_udec rbx
    print_lit " us", 10
    sys_exit 0

; elapsed_ns(start*, end*) -> rax = end - start in nanoseconds
elapsed_ns:
    mov rax, [rsi + timespec.tv_sec]
    sub rax, [rdi + timespec.tv_sec]
    imul rax, rax, 1000000000
    add rax, [rsi + timespec.tv_nsec]
    sub rax, [rdi + timespec.tv_nsec]   ; may borrow from the seconds: still right
    ret
```

```sh
tools/nkbuild timing.asm && build/timing
```
```text
seconds since the epoch: 1797386820
slept 250 ms, measured 250063123 ns = 250 ms + 63123 ns
100M-iteration loop took 26256 us
```

The numbers change with every run and every machine: a sleep always lasts a little longer than asked, and the loop speed depends on the CPU.

## Step by step

### 1. `struct timespec`
Both calls use the same 16-byte structure: seconds and nanoseconds, two qwords. A `struc` names the fields; `timespec_size` is 16. Buffers for results go in `.bss`, the constant sleep time in `.data` with `istruc`.

### 2. Which clock
- `CLOCK_REALTIME` is the wall clock. It can jump when the system time is set (NTP, the user), so it is wrong for measuring intervals.
- `CLOCK_MONOTONIC` counts steadily from an arbitrary point (boot). Use it for durations and timeouts.

Both constants are in [[Time and Poll Constants]]. [[sys_clock_gettime]] `CLOCK, &ts` fills the structure and returns 0.

### 3. Sleeping
[[sys_nanosleep]] `&req, &rem` pauses for `req`. If a signal interrupts it, it returns `-EINTR` and, when `rem` is not 0, writes the time that was left into `rem`, so a loop can sleep again for the rest. With `rem` = 0 the remainder is discarded. `tv_nsec` must be below 1 000 000 000, otherwise the call fails with `-EINVAL`: write 1.5 s as `tv_sec = 1, tv_nsec = 500000000`.

### 4. Elapsed time
`elapsed_ns` computes `(end.sec - start.sec) * 1 000 000 000 + (end.nsec - start.nsec)`. The nanosecond difference may be negative (the seconds ticked over between the two readings); the sum is still correct because it is all done in 64-bit two's complement arithmetic. A 64-bit nanosecond count lasts 292 years.

### 5. Converting for printing
`div rcx` divides the 128-bit value `rdx:rax` by `rcx`: quotient in `rax`, remainder in `rdx`. Clear `rdx` first (`xor edx, edx`), or the division uses garbage and may fault. Division by 1 000 000 gives milliseconds and the leftover nanoseconds; by 1000, microseconds. The values are saved in callee-saved registers (`rbx`, `r12`) before [[print_lit]] and [[print_udec]], which clobber `rax`, `rcx`, `rdx` ([[Clobbered Registers]]).

### 6. Timing code
Read the monotonic clock before and after. For short pieces of code, repeat them many times in a loop and divide, because one `clock_gettime` costs tens of nanoseconds. The example loop of 100 million `dec`/`jnz` took about 26 ms: roughly 0.26 ns, or one clock cycle, per iteration.

## Variations

- **A ticker:** sleep in a loop and print something each time; for a steady rate without drift, compute the next deadline (`start + n * period`) and sleep until it with [[sys_clock_nanosleep]] and the flag `TIMER_ABSTIME`: `sys_clock_nanosleep CLOCK_MONOTONIC, TIMER_ABSTIME, deadline, 0`.
- **Milliseconds since the program started:** read `CLOCK_MONOTONIC` once at start and subtract in a helper, as `SDL_GetTicks` does ([[Recipe - SDL2 Game Loop]]).
- **Waiting for input with a timeout:** [[sys_poll]] with a timeout in milliseconds sleeps until data arrives *or* the time runs out ([[Recipe - Interactive Terminal Program]]).
- **`gettimeofday`:** [[sys_gettimeofday]] `tv, 0` fills `struct timeval { tv_sec; tv_usec }` (microseconds); the second argument (time zone) should be 0.
- **Date and time as text:** in a `main` program use libc: `time`, `localtime_r` and `strftime` ([[Recipe - Call Any C Function]]).
- **Time a child process:** read the monotonic clock around `fork` ... `wait4` ([[Recipe - Run Another Program]]).
- **Cycle counts:** `rdtsc` puts a 64-bit cycle counter in `edx:eax`; `shl rdx, 32` / `or rax, rdx` combines it. Fine for comparing two versions of a loop on the same machine; not a measure of real time.

## See also
- [[sys_clock_gettime]], [[sys_nanosleep]], [[sys_clock_nanosleep]], [[sys_gettimeofday]]
- [[Time and Poll Constants]]
- [[Recipe - SDL2 Game Loop]]
- [[print_udec]]
