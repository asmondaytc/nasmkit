---
tags: [instruction, group/system]
aliases: [RDTSCP]
---
# RDTSC

Read the time-stamp counter, a 64-bit counter that increases at a constant rate, into `edx:eax`. `rdtscp` does the same, waits for earlier instructions to finish first, and also loads `ecx` with a per-CPU value (`TSC_AUX`).

**Forms:** `rdtsc` (`0F 31`) · `rdtscp` (`0F 01 F9`) · **Extension:** TSC (CPUID 1 EDX bit 4, every x86-64 CPU); RDTSCP (CPUID `0x80000001` EDX bit 27)

## Operation
```text
rdtsc:   edx:eax = TSC                    ; upper halves of rdx and rax zeroed
rdtscp:  wait until all earlier instructions have executed
         edx:eax = TSC;  ecx = IA32_TSC_AUX
```
Combine the halves: `shl rdx, 32` / `or rax, rdx`.

On current CPUs the TSC runs at a **fixed** frequency (the base/nominal clock, "invariant TSC"; Linux flags `constant_tsc` and `nonstop_tsc`, both present on this machine), independent of turbo and power states. It counts wall-clock time, **not** core clock cycles: when the core boosts above the nominal frequency, one TSC tick is more than one cycle.

On Linux, `TSC_AUX` holds the CPU number in the low 12 bits and the NUMA node above them, so `rdtscp` also tells you which core you ran on (2 in the test on this machine).

## Flags
Not affected.

## Examples
How many ticks does one `getpid` system call take?

```nasm
; tsc.asm - how many TSC ticks does one getpid system call take?
%include "io.inc"

N equ 100000

section .text
global _start
_start:
    lfence                      ; earlier instructions finish first
    rdtsc                       ; edx:eax = time-stamp counter
    shl rdx, 32
    or  rax, rdx
    mov r12, rax                ; r12 = start

    mov ebx, N
.loop:
    sys_getpid
    dec ebx
    jnz .loop

    rdtscp                      ; waits for the loop to finish; ecx = TSC_AUX
    lfence                      ; nothing later starts before the read
    shl rdx, 32
    or  rax, rdx
    sub rax, r12                ; total ticks

    xor edx, edx
    mov ecx, N
    div rcx                     ; rax = ticks per call
    mov rbx, rax
    print_lit "ticks per getpid: "
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
ticks per getpid: 940
```
(929 on the next run. The number depends heavily on the kernel's speculative-execution mitigations.)

## Measuring carefully
- **Order the reads.** `rdtsc` is not serialising: the CPU may execute it before earlier instructions finish or after later ones start. Fence it: `lfence` / `rdtsc` / `lfence` at both ends, or `rdtscp` / `lfence` at the end (as above). See [[MFENCE]].
- **Repeat and take the minimum (or median).** Interrupts, page faults and other processes add noise. Time many iterations, run several times.
- **Warm up.** The first iteration pays for cache misses, page faults and branch-predictor training.
- **Ticks are not cycles.** Divide by the TSC frequency for time; to compare with published latencies (in core cycles) use `perf stat`, which reads the real cycle counter.
- **Do not time a single instruction**; time a long dependency chain of it and divide. [[Instruction Performance Basics]] has an example.
- For wall-clock time between events, [[sys_clock_gettime]] with `CLOCK_MONOTONIC` gives nanoseconds directly. See [[Recipe - Measure Time and Sleep]].

## Notes
- `rdtsc` can be disabled for user mode by the OS (CR4.TSD, via `prctl(PR_SET_TSC)`); it then raises `SIGSEGV`. Normal Linux processes may use it.
- `rdtscp` clobbers `rcx` in addition to `rdx:rax`.
- `rdpid` (CPUID 7 ECX bit 22) reads `TSC_AUX` alone, without the counter.

## See also
- [[MFENCE]] (LFENCE): ordering
- [[Instruction Performance Basics]]
- [[Recipe - Measure Time and Sleep]], [[sys_clock_gettime]]
- [[CPUID]]
