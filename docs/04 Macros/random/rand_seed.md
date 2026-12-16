---
tags: [macro, layer/random]
layer: "[[random.inc]]"
---
# rand_seed

Start the random number generator. With a seed you get the same sequence every run (tests, replays, reproducible bugs); without one it is seeded from the kernel and differs every run.

## Syntax
```nasm
rand_seed            ; from the operating system (getrandom)
rand_seed SEED       ; fixed: same numbers every run
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `SEED` | any 64-bit number (optional) | register, immediate, `qword [mem]` |

## Result
The generator's 256-bit state is set. Nothing is returned.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; dice.asm - roll dice: reproducible with a seed, different without one
%include "random.inc"
%include "fmt.inc"

section .text
global _start
_start:
    rand_seed 2024              ; fixed seed: same rolls every run
    xor ebx, ebx
.roll:
    rand_range 6
    inc rax                     ; 1..6
    print "%d ", rax
    inc rbx
    cmp rbx, 10
    jb .roll
    print "\n"
    rand_seed 2024              ; same seed again: same sequence
    rand_range 6
    inc rax
    print "first again: %d\n", rax
    sys_exit 0
```
```text
1 5 1 1 5 2 3 2 4 1 
first again: 1
```
Run it again and the ten rolls are the same, because the seed is fixed. Seeding again with the same value restarts the same sequence.

## Notes
- **You do not have to call it.** The first [[rand]] (or [[rand_range]], [[rand_double]]) without any `rand_seed` seeds from the operating system by itself.
- **With a seed:** the 64-bit seed is expanded into the 256-bit state with SplitMix64, the method the generator's authors recommend; even seeds 1, 2, 3 give unrelated sequences.
- **Without a seed:** 32 bytes come from the `getrandom` system call (318), which uses the kernel's random pool. On a kernel without `getrandom` it falls back to the CPU's time-stamp counter.
- Seed once at the start of the program, not before every number: re-seeding with the time in a loop gives repeated values.

## Under the hood
`nk_rand_seed(seed)` runs SplitMix64 four times to fill `state[0..3]`; `nk_rand_seed_os()` calls `getrandom(state, 32, 0)`.

## See also
- [[rand]], [[rand_range]], [[rand_double]], [[random.inc]]
