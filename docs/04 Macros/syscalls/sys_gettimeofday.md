---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_gettimeofday

Read the wall-clock time as seconds and microseconds since 1970-01-01 UTC. An older interface; [[sys_clock_gettime]] is preferred for new code.

**Syscall:** number 96 (`SYS_gettimeofday`) · `man 2 gettimeofday` · `int gettimeofday(struct timeval *tv, struct timezone *tz);`

## Syntax
```nasm
sys_gettimeofday TV, TZ
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TV` | address of a 16-byte `struct timeval` to fill | label, register |
| `TZ` | obsolete time zone struct: **always pass 0** | 0 |

### struct timeval (16 bytes)
| Offset | Size | Field | Meaning |
|---|---|---|---|
| 0 | 8 | `tv_sec` | seconds since the epoch |
| 8 | 8 | `tv_usec` | microseconds, 0 to 999 999 |

## Result
- `rax` = 0 and the struct filled.
- `rax` = `-EFAULT` (14) for a bad address. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .bss
tv: resq 2                      ; struct timeval { tv_sec, tv_usec }

section .text
global _start
_start:
    sys_gettimeofday tv, 0      ; timezone pointer: always 0
    or_die "gettimeofday"
    print_lit "seconds: "
    print_udec qword [tv]
    print_lit ", microseconds: "
    print_udec qword [tv + 8]
    print_nl
    sys_exit 0
```
```text
seconds: 1797386635, microseconds: 149884
```

## Notes
- **Microseconds, not nanoseconds:** `tv_usec` looks like `tv_nsec` in `timespec` but counts 1000 times slower.
- This is wall-clock time and can jump. For measuring durations use [[sys_clock_gettime]] with `CLOCK_MONOTONIC`.
- The `TZ` argument has not been meaningful for decades; the kernel's zone information is not your local time zone.

## Under the hood
```nasm
    ; sys_gettimeofday tv, 0  expands to:
    sys SYS_gettimeofday, tv, 0
```

## See also
- [[sys_clock_gettime]]
- [[sys_nanosleep]]
- [[Recipe - Measure Time and Sleep]]
