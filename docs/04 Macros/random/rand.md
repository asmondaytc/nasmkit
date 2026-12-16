---
tags: [macro, layer/random]
layer: "[[random.inc]]"
---
# rand

Return 64 random bits in `rax`. The base of the other `rand_*` macros.

## Syntax
```nasm
rand
```

## Parameters
None.

## Result
- `rax` = the next 64-bit value of the xoshiro256\*\* generator. Every bit is equally likely to be 0 or 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; randd.asm - rand and rand_double with a fixed seed
%include "random.inc"
%include "fmt.inc"

section .text
global _start
_start:
    rand_seed 1
    rand
    print "rand:        0x%016x\n", rax
    rand_double
    print "rand_double: %f\n", rax
    rand_range 0
    print "range 0:     %d\n", rax
    sys_exit 0
```
```text
rand:        0xb3f2af6d0fc710c5
rand_double: 0.520437
range 0:     0
```
With seed 1 these exact values come out on every machine: the test suite checks the generator against a reference implementation this way.

## Notes
- If nothing was seeded yet, the first call seeds from the operating system (see [[rand_seed]]).
- For a number in a range use [[rand_range]], not `rand` followed by `div`: `rand % 6` is slightly biased (the remainders that fit an extra time into 2⁶⁴ come up more often), and [[rand_range]] is also faster.
- **Not for secrets.** The output of xoshiro256\*\* can be predicted from earlier outputs. For keys, passwords or tokens read bytes from the `getrandom` system call directly ([[sys]] `318, buf, len, 0`).
- Not thread-safe: there is one generator per program.

## Under the hood
xoshiro256\*\* (Blackman and Vigna): `result = rotl(s1 * 5, 7) * 9`, then the four state words are mixed with shifts, xors and a rotation. About a nanosecond per number; period 2²⁵⁶ − 1.

## See also
- [[rand_seed]], [[rand_range]], [[rand_double]]
