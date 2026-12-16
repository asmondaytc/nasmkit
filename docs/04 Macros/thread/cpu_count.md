---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# cpu_count

`rax` = how many CPUs this process may run on: the number of threads that can really run at the same time.

## Syntax
```nasm
cpu_count
```

## Parameters
None.

## Result
- `rax` = the number of CPUs in the process's CPU affinity mask, at least 1. On a machine with hyper-threading (SMT) every core counts twice: a 6-core Ryzen 5 5600X gives 12.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; cpu_count.asm - how many threads to start
%include "fmt.inc"
%include "thread.inc"

section .text
global _start
_start:
    cpu_count
    mov rbx, rax
    print "this process may run on %d CPUs\n", rbx
    .if rbx > 8
        mov ebx, 8                      ; a limit of our own
    .endif
    print "starting %d workers\n", rbx
    sys_exit 0
```
```text
this process may run on 12 CPUs
starting 8 workers
```
That is the 12-thread machine above. `taskset` limits a program to some CPUs, and `cpu_count` sees it:
```text
$ taskset -c 0-2 ./cpu_count
this process may run on 3 CPUs
starting 3 workers
```

## Notes
- **What it counts** is the CPUs the program is *allowed* to use (`sched_getaffinity`), not the CPUs in the machine. That is the number you want: `taskset`, `numactl`, systemd's `CPUAffinity=` and container CPU sets all shrink it. (A container's CPU *quota*, such as `docker run --cpus=2`, is not an affinity and is not seen.)
- [[parallel_for]] with `THREADS` = 0 starts this many threads (at most 64).
- **More threads than CPUs** gain nothing for work that only computes; they take turns. For work that waits (reading files, the network) more threads than CPUs can help.
- Hyper-threads share a core's arithmetic units: 12 threads on 6 cores are faster than 6, but not twice as fast. In [[Recipe - Use All CPU Cores]], 12 threads give about 6 times the speed of one.
- Each call is a system call: call it once.

## Under the hood
```nasm
    call nk_cpu_count                   ; lib/thread.asm
```
[[nk_cpu_count]] calls `sched_getaffinity(0, 128, buf)` (a mask of up to 1024 CPUs, on its stack) and counts the set bits with `popcnt`; if the call fails, 1.

## See also
- [[parallel_for]], [[thread_start]], [[cpu_has]]
- [[thread.inc]]
