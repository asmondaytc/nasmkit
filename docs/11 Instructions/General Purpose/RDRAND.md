---
tags: [instruction, group/system]
aliases: [RDSEED]
---
# RDRAND

Read a random number from the CPU's hardware random number generator. **CF = 1 means the destination holds a valid random value; CF = 0 means no value was available** (the destination is then 0) and you must try again. `rdseed` reads from the entropy source more directly (for seeding other generators) and fails more often.

**Forms:** `rdrand r16/r32/r64` · `rdseed r16/r32/r64` · **Extension:** RDRAND (CPUID 1 ECX bit 30) · RDSEED (CPUID 7 EBX bit 18). Both are present on this machine.

## Operation
```text
if random data is ready:  dest = random;  CF = 1
else:                     dest = 0;       CF = 0
OF = SF = ZF = AF = PF = 0
```
`rdrand` returns the output of a cryptographically secure DRBG (AES-CTR based on Intel, per the Intel documentation) that is reseeded from the hardware entropy source. `rdseed` returns values closer to that entropy source, suitable as a seed.

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 1 = valid | 0 | 0 | 0 | 0 | 0 |

## Examples
Always use a retry loop. Intel recommends giving up after 10 failed `rdrand` attempts (it then indicates a hardware problem):

```nasm
; rnd.asm - five random 64-bit numbers from the CPU's generator
%include "io.inc"

section .text
global _start
_start:
    mov r12d, 5                 ; how many numbers
.next:
    mov r13d, 10                ; retry budget for one number
.try:
    rdrand rbx                  ; CF=1: rbx is valid; CF=0: no data yet
    jc  .got
    pause
    dec r13d
    jnz .try
    fail "rdrand: no random data after 10 tries"
.got:
    print_hex rbx, 16
    print_nl
    dec r12d
    jnz .next
    sys_exit 0
```
```text
0xc47c6d7bd5455055
0x43548ef8fa69bf83
0x7c0a57383972dbf3
0x0a53f7d21125b926
0xb38591bda88bc161
```
(Different every run, of course.)

A random number in `0 … n−1` without modulo bias is more work than `div`; for a quick, slightly biased value:
```nasm
    ; rax = random % 6 + 1  (a die roll; bias is negligible for small n with 64-bit input)
.r: rdrand rax
    jnc .r
    xor edx, edx
    mov ecx, 6
    div rcx
    lea rax, [rdx+1]
```

## Notes
- **Check CF every time.** A failed `rdrand` writes 0: code without the check silently gets zeros.
- **`rdseed` fails much more often** under load (it can be drained faster than the entropy source refills). Loop with `pause` and no fixed limit, or fall back.
- **Trust.** Some systems mix `rdrand` into other sources rather than using it alone (the Linux kernel does). Some AMD processors have returned a constant all-ones value with CF = 1 (older families after suspend/resume; early Ryzen 3000 firmware in 2019) until fixed by firmware or microcode; checking for an all-ones value is a cheap sanity test.
- For keys and secrets in user programs the usual source is the `getrandom` system call (number 318), which nasmkit wraps as [[sys_getrandom]]. `rdrand` needs no system call but is not fast: measured on this Ryzen, about 670 TSC ticks per 64-bit value, comparable to the 930-tick `getpid` call in [[RDTSC]]. Use it for seeds and keys, not for bulk random data.
- Inside a VM, the hypervisor can hide the feature bit.

## See also
- [[CPU Feature Detection]]
- [[DIV]]: range reduction
- [[sys_getrandom]]: random bytes from the kernel
- [[RDTSC]]
