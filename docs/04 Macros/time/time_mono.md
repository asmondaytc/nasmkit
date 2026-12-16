---
tags: [macro, layer/time]
layer: "[[time.inc]]"
---
# time_mono

Read the monotonic clock in nanoseconds. It never jumps backwards or forwards when the date is changed, so the difference between two readings is a reliable duration.

## Syntax
```nasm
time_mono
```

## Parameters
None.

## Result
- `rax` = nanoseconds since an arbitrary point (usually the boot). Only differences mean anything.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
From [[time_now]]:
```nasm
    time_mono
    mov r12, rax
    sleep_ms 250
    time_mono
    sub rax, r12                ; nanoseconds
    xor edx, edx
    mov ecx, 1000000
    div rcx
    print "sleep_ms 250 took %d ms\n", rax
```
```text
sleep_ms 250 took 250 ms
```

## Notes
- A signed 64-bit count of nanoseconds lasts about 292 years, so overflow is not a concern.
- For very short code (a few hundred instructions) the time-stamp counter is finer: see [[RDTSC]] and [[Instruction Performance Basics]].

## Under the hood
`clock_gettime(CLOCK_MONOTONIC, &ts)`; `rax = ts.tv_sec * 1 000 000 000 + ts.tv_nsec`.

## See also
- [[time_now]], [[sleep_ms]], [[Recipe - Measure Time and Sleep]]
