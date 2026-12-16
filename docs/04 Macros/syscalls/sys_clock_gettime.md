---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_clock_gettime

Read a clock into a `struct timespec`: wall-clock time, or a monotonic clock for measuring intervals.

**Syscall:** number 228 (`SYS_clock_gettime`) · `man 2 clock_gettime` · `int clock_gettime(clockid_t clockid, struct timespec *tp);`

## Syntax
```nasm
sys_clock_gettime CLOCK, TIMESPEC
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CLOCK` | `CLOCK_REALTIME` (0) wall-clock time since 1970-01-01 UTC; `CLOCK_MONOTONIC` (1) time since an arbitrary start, never jumps | immediate |
| `TIMESPEC` | address of a 16-byte `struct timespec` to fill: `tv_sec` (qword at +0), `tv_nsec` (qword at +8) | label, register |

The `timespec` layout is shown in [[sys_nanosleep#struct timespec (16 bytes)]]. Other clocks (not defined in `syscalls.inc`): `CLOCK_PROCESS_CPUTIME_ID` 2, `CLOCK_THREAD_CPUTIME_ID` 3, `CLOCK_MONOTONIC_RAW` 4, `CLOCK_BOOTTIME` 7.

## Result
- `rax` = 0 and the struct filled.
- `rax` = `-EINVAL` (22, unknown clock) or `-EFAULT` (14, bad address). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Measure a 0.25 s sleep in milliseconds, then print the Unix time:

```nasm
%include "io.inc"

section .data
delay: dq 0, 250000000          ; 0.25 s

section .bss
t0: resq 2                      ; struct timespec { tv_sec, tv_nsec }
t1: resq 2

section .text
global _start
_start:
    sys_clock_gettime CLOCK_MONOTONIC, t0
    sys_nanosleep delay, 0
    sys_clock_gettime CLOCK_MONOTONIC, t1

    ; elapsed ns = (t1.sec - t0.sec) * 1e9 + (t1.nsec - t0.nsec)
    mov rax, [t1]
    sub rax, [t0]
    imul rax, rax, 1000000000
    add rax, [t1 + 8]
    sub rax, [t0 + 8]
    xor edx, edx
    mov ecx, 1000000
    div rcx                     ; -> milliseconds
    mov rbx, rax
    print_lit "slept for "
    print_udec rbx
    print_lit " ms", 10

    sys_clock_gettime CLOCK_REALTIME, t0
    print_lit "seconds since 1970: "
    print_udec qword [t0]
    print_nl
    sys_exit 0
```
```text
slept for 250 ms
seconds since 1970: 1797386635
```

## Notes
- **Measure intervals with `CLOCK_MONOTONIC`.** `CLOCK_REALTIME` can jump when the clock is set or adjusted by NTP.
- **Elapsed time** = `(t1.sec - t0.sec) * 1 000 000 000 + (t1.nsec - t0.nsec)` nanoseconds. The nanosecond difference can be negative; the formula handles it as long as you combine before dividing.
- **Speed:** the C library answers this from the vDSO without entering the kernel. The macro always makes a real syscall, which is several times slower: fine for timing frames, noticeable in a tight inner loop.
- For a calendar date you have to convert the seconds yourself (or call C's `localtime` with [[ccall]] in a libc program).

## Under the hood
```nasm
    ; sys_clock_gettime CLOCK_MONOTONIC, t0  expands to:
    sys SYS_clock_gettime, 1, t0
```

## See also
- [[sys_nanosleep]]
- [[sys_gettimeofday]]: the older microsecond interface
- [[Time and Poll Constants]]
- [[Recipe - Measure Time and Sleep]]
