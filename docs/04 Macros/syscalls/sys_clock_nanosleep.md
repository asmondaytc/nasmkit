---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_clock_nanosleep

Sleep for a time measured on a chosen clock, or until an absolute time on that clock. The absolute form gives ticks without drift.

**Syscall:** number 230 (`SYS_clock_nanosleep`) · `man 2 clock_nanosleep` · `int clock_nanosleep(clockid_t clockid, int flags, const struct timespec *request, struct timespec *remain);`

## Syntax
```nasm
sys_clock_nanosleep CLOCK, FLAGS, REQ, REM
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CLOCK` | `CLOCK_MONOTONIC` (1) for intervals, `CLOCK_REALTIME` (0) for wall-clock times | immediate |
| `FLAGS` | 0: `REQ` is a duration; `TIMER_ABSTIME` (1): `REQ` is a point in time on `CLOCK` | immediate |
| `REQ` | address of a `struct timespec` (seconds at 0, nanoseconds at 8) | label, register |
| `REM` | address of a `timespec` for the time left if interrupted, or 0; unused with `TIMER_ABSTIME` | label, register, 0 |

## Result
- `rax` = 0 after the full time, or at once if an absolute time has already passed.
- `rax` = `-EINTR` (4) if a signal handler interrupted the sleep, `-EINVAL` (22) for a bad clock or `tv_nsec` outside 0-999 999 999, `-EFAULT` (14). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Sleep 50 ms, then sleep until 200 ms after the start:

```nasm
%include "io.inc"

section .data
delay: dq 0, 50000000               ; 50 ms

section .bss
t0:       resq 2
t1:       resq 2
deadline: resq 2

section .text
global _start
_start:
    sys_clock_gettime CLOCK_MONOTONIC, t0
    ; relative: sleep 50 ms
    sys_clock_nanosleep CLOCK_MONOTONIC, 0, delay, 0
    mov r15, rax
    print_lit "relative sleep: "
    print_sdec r15
    print_nl
    ; absolute: sleep until t0 + 200 ms
    mov rax, [t0]
    mov rdx, [t0 + 8]
    add rdx, 200000000
    cmp rdx, 1000000000
    jb .no_carry
    sub rdx, 1000000000
    inc rax
.no_carry:
    mov [deadline], rax
    mov [deadline + 8], rdx
    sys_clock_nanosleep CLOCK_MONOTONIC, TIMER_ABSTIME, deadline, 0
    sys_clock_gettime CLOCK_MONOTONIC, t1
    mov rax, [t1]                   ; elapsed ms since t0
    sub rax, [t0]
    imul rbx, rax, 1000
    mov rax, [t1 + 8]
    sub rax, [t0 + 8]
    cqo
    mov rcx, 1000000
    idiv rcx
    add rbx, rax
    print_lit "deadline reached after "
    print_udec rbx
    print_lit " ms", 10
    sys_exit 0
```
```text
relative sleep: 0
deadline reached after 201 ms
```
The millisecond count may be 1 higher on a busy machine.

## Notes
- **For a steady rate, use `TIMER_ABSTIME`:** compute the next deadline as `start + n * period` and sleep until it. A relative sleep in a loop drifts by the time the loop body takes.
- **After `-EINTR` with `TIMER_ABSTIME`**, just call again with the same deadline; no remaining time has to be computed.
- With `FLAGS` = 0 and `CLOCK_MONOTONIC` it behaves like [[sys_nanosleep]].
- Normalise the `timespec`: when adding nanoseconds, carry into seconds at 1 000 000 000, as the example does.

## Under the hood
```nasm
    ; sys_clock_nanosleep CLOCK_MONOTONIC, TIMER_ABSTIME, deadline, 0  expands to:
    sys SYS_clock_nanosleep, 1, 1, deadline, 0
```

## See also
- [[sys_nanosleep]], [[sys_clock_gettime]]
- [[Recipe - Measure Time and Sleep]]
- [[Time and Poll Constants]]
