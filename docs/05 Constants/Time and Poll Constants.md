---
tags: [constants]
source: include/syscalls.inc
---
# Time and Poll Constants

Clock IDs for [[sys_clock_gettime]] and [[sys_clock_nanosleep]], event bits for [[sys_poll]], the `select` set size, the epoll constants (defined in [[syscalls.inc]]), and the layouts of the structures these calls use.

## Clocks
| Name | Value | Meaning |
|---|---|---|
| `CLOCK_REALTIME` | 0 | wall-clock time, seconds since 1970-01-01 UTC; jumps when the system time is set |
| `CLOCK_MONOTONIC` | 1 | time since an arbitrary start (boot); never jumps: use it to measure durations |
| `TIMER_ABSTIME` | 1 | flag for [[sys_clock_nanosleep]]: the time is a deadline on the clock, not a duration |

## Poll events
| Name | Value | Meaning |
|---|---|---|
| `POLLIN` | 0x0001 | data to read (or a connection to accept, or end of file) |
| `POLLOUT` | 0x0004 | writing will not block |

[[sys_poll]] may also report, in `revents` only: `POLLERR` (0x0008, error), `POLLHUP` (0x0010, hang-up: the other end closed), `POLLNVAL` (0x0020, descriptor not open). These three have no names in `syscalls.inc`.

## select
| Name | Value | Meaning |
|---|---|---|
| `FD_SETSIZE` | 1024 | bits in an `fd_set` for [[sys_select]]: reserve `FD_SETSIZE / 8` (128) bytes |

## epoll
| Name | Value | Meaning |
|---|---|---|
| `EPOLL_CLOEXEC` | 0x80000 | [[sys_epoll_create1]] flag: close on [[sys_execve]] |
| `EPOLL_CTL_ADD` | 1 | [[sys_epoll_ctl]]: start watching a descriptor |
| `EPOLL_CTL_DEL` | 2 | stop watching it |
| `EPOLL_CTL_MOD` | 3 | change its events or data |
| `EPOLLIN` | 0x0001 | data to read (same value as `POLLIN`) |
| `EPOLLOUT` | 0x0004 | writing will not block |
| `EPOLLERR` | 0x0008 | error; always reported |
| `EPOLLHUP` | 0x0010 | hang-up; always reported |
| `EPOLLET` | 0x80000000 | edge-triggered: report only new readiness. Too large for a macro's immediate argument; store it with `mov dword` or `dd` |
| `EPOLL_EVENT_SIZE` | 12 | `sizeof(struct epoll_event)`: packed, `events` (dword) at 0, `data` (qword) at 4 |

## Structures
**struct timespec**, 16 bytes ([[sys_nanosleep]], [[sys_clock_gettime]]):

| Offset | Size | Field |
|---|---|---|
| 0 | 8 | `tv_sec`: seconds |
| 8 | 8 | `tv_nsec`: nanoseconds, 0 to 999 999 999 |

**struct timeval**, 16 bytes ([[sys_gettimeofday]]): `tv_sec` at 0, `tv_usec` (microseconds) at 8.

**struct pollfd**, 8 bytes each; [[sys_poll]] takes an array of them:

| Offset | Size | Field |
|---|---|---|
| 0 | 4 | `fd`: descriptor to watch (negative = skip this entry) |
| 4 | 2 | `events`: what to wait for (`POLLIN \| POLLOUT`) |
| 6 | 2 | `revents`: filled in by the kernel |

```nasm
section .data
pfd:    dd STDIN                    ; fd
        dw POLLIN                   ; events
        dw 0                        ; revents
section .text
    sys_poll pfd, 1, 5000           ; wait up to 5 s for input
    test rax, rax                   ; 0 = timed out, 1 = ready, <0 = -errno
    jz .timeout
    test word [pfd + 6], POLLIN
    jnz .can_read
```

## Example
```nasm
; k_time.asm - measure a 250 ms sleep with CLOCK_MONOTONIC
%include "io.inc"

section .data
nap:    dq 0, 250000000             ; struct timespec: 0 s, 250 000 000 ns

section .bss
t0:     resq 2                      ; tv_sec, tv_nsec
t1:     resq 2

section .text
global _start
_start:
    sys_clock_gettime CLOCK_MONOTONIC, t0
    sys_nanosleep nap, 0
    sys_clock_gettime CLOCK_MONOTONIC, t1
    mov rax, [t1]                   ; elapsed ms = dsec*1000 + dnsec/1e6
    sub rax, [t0]
    imul rbx, rax, 1000
    mov rax, [t1 + 8]
    sub rax, [t0 + 8]
    cqo
    mov rcx, 1000000
    idiv rcx
    add rbx, rax
    print_lit "slept about "
    print_udec rbx
    print_lit " ms", 10
    sys_exit 0
```
```text
slept about 251 ms
```
The number varies by a millisecond or so from run to run.

## See also
- [[Recipe - Measure Time and Sleep]]
- [[sys_poll]], [[sys_nanosleep]], [[sys_clock_gettime]], [[sys_gettimeofday]]
- [[sys_clock_nanosleep]], [[sys_select]], [[sys_epoll_create1]], [[sys_epoll_ctl]], [[sys_epoll_wait]]
- [[Example - echo_server]]
