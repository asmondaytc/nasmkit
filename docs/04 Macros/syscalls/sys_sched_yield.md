---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_sched_yield

Give up the rest of the current time slice so that other runnable threads and processes get the CPU first.

**Syscall:** number 24 (`SYS_sched_yield`) · `man 2 sched_yield` · `int sched_yield(void);`

## Syntax
```nasm
sys_sched_yield
```

## Parameters
None.

## Result
- `rax` = 0. On Linux this call always succeeds.

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
Yield in a loop, as a busy-wait might:

```nasm
%include "io.inc"

section .text
global _start
_start:
    xor r12d, r12d
.spin:                              ; a polite busy-wait: 1000 yields
    sys_sched_yield
    mov r15, rax
    inc r12
    cmp r12, 1000
    jb .spin
    print_lit "yielded "
    print_udec r12
    print_lit " times, last result "
    print_sdec r15
    print_nl
    sys_exit 0
```
```text
yielded 1000 times, last result 0
```

## Notes
- **It is not a sleep.** If nothing else wants this CPU, the call returns at once. To wait for a time use [[sys_nanosleep]] or [[sys_clock_nanosleep]]; to wait for input use [[sys_poll]].
- Useful inside a spin loop that waits for another thread or process to change shared memory, so the loop does not starve the one it is waiting for.
- With the normal scheduler the effect is weak; do not rely on it for ordering.

## Under the hood
```nasm
    ; sys_sched_yield  expands to:
    mov eax, 24
    syscall
```

## See also
- [[sys_nanosleep]], [[sys_clock_nanosleep]]
- [[sys_poll]]
