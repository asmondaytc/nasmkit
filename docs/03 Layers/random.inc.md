---
tags: [layer]
---
# random.inc

Pseudo-random numbers: seeded for reproducible runs or from the kernel for different ones, with unbiased ranges and doubles.

```nasm
%include "random.inc"
    rand_seed                ; optional: from the OS (also automatic)
    rand_range 6             ; rax = 0..5
```

## When to use it
Games, simulations, sampling, shuffling, test data. **Not** for passwords, keys or tokens: read bytes from the kernel with [[sys_getrandom]] for those (see [[rand]]).

## What it includes
- [[syscalls.inc]]. The routines are in `lib/random.asm`; no libc needed.

## Macros
| Macro | What it does |
|---|---|
| [[rand_seed]] `[SEED]` | seed from the OS, or with a fixed number for repeatable runs |
| [[rand]] | `rax` = 64 random bits |
| [[rand_range]] `N` | `rax` = 0 … N-1, no bias |
| [[rand_double]] | `xmm0` (and `rax` bits) = double in [0, 1) |

## The generator
xoshiro256\*\* by David Blackman and Sebastiano Vigna: 256 bits of state, period 2²⁵⁶ − 1, passes the standard statistical test suites, about a nanosecond per number. Fixed seeds are spread into the state with SplitMix64. The test suite checks the first values for a seed against a reference implementation, so a given seed gives the same numbers on every machine.

**Threads:** there is one generator per program and it takes no lock, so use it from one thread at a time (or give each thread its own numbers some other way).

## Minimal program
```nasm
; osseed.asm - without rand_seed, rand seeds itself from the kernel
%include "random.inc"
%include "fmt.inc"

section .text
global _start
_start:
    rand_range 1000000
    print "%d\n", rax
    sys_exit 0
```
```text
$ ./build/osseed
362733
$ ./build/osseed
540494
```
No `rand_seed`: the first call seeds itself from the kernel, so every run differs.

## See also
- [[Recipe - SDL2 Game Loop]]
