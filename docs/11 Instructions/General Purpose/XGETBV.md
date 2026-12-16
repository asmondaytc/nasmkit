---
tags: [instruction, group/system]
---
# XGETBV

Read an extended control register: `ecx` selects it, the value comes back in `edx:eax`. Register 0 (**XCR0**) says which register sets the operating system saves and restores on a context switch. A program checks it before using AVX or AVX-512: the CPU may support those instructions, but if the OS does not save the `ymm`/`zmm` registers they cannot be used.

**Forms:** `xgetbv` (no operands; `ecx` in, `edx:eax` out) · **Extension:** XSAVE; usable only when CPUID leaf 1 ECX bit 27 (OSXSAVE) is 1

## Operation
```text
if CR4.OSXSAVE = 0: #UD (SIGILL)
edx:eax := XCR[ecx]        ; ecx = 0: XCR0; ecx = 1: XINUSE (if CPUID 0xD.1 EAX bit 2)
upper halves of rax, rdx := 0
```

| XCR0 bit | State the OS saves | Needed for |
|---|---|---|
| 0 | x87 | (always 1) |
| 1 | SSE (`xmm`, MXCSR) | SSE, AVX |
| 2 | AVX (upper halves of `ymm`) | AVX, AVX2, FMA, F16C |
| 5, 6, 7 | opmask `k0`–`k7`, upper `zmm0`–`15`, `zmm16`–`31` | AVX-512 |
| 9 | protection keys (PKRU) | `rdpkru`/`wrpkru` |

## Flags
Not affected.

## Examples
```nasm
; xgetbv.asm - which register sets does the OS save on a context switch?
%include "fmt.inc"

section .text
global _start
_start:
    mov eax, 1
    cpuid
    bt ecx, 27                          ; OSXSAVE: may we use xgetbv?
    jnc .no_xgetbv
    xor ecx, ecx                        ; XCR0
    xgetbv                              ; edx:eax
    mov ebx, eax
    print "XCR0 = 0x%x\n", rbx
    mov eax, ebx
    and eax, 6
    .if eax == 6
        print "ymm registers saved: AVX can be used\n"
    .endif
    mov eax, ebx
    and eax, 0xE6
    .if eax == 0xE6
        print "zmm registers saved: AVX-512 can be used\n"
    .else
        print "no AVX-512 state\n"
    .endif
    sys_exit 0
.no_xgetbv:
    print "OSXSAVE is off: no AVX\n"
    sys_exit 0
```
```text
XCR0 = 0x207
ymm registers saved: AVX can be used
no AVX-512 state
```
On this machine (Zen 3) bits 0, 1, 2 and 9 are set: x87, SSE, AVX, PKRU; no AVX-512.

## Notes
- **Check OSXSAVE first.** On a CPU or OS without it, `xgetbv` itself raises `SIGILL`.
- The full AVX check: CPUID 1 ECX bits 27 (OSXSAVE) and 28 (AVX) set, and `(XCR0 & 6) == 6`; for AVX2 also CPUID 7.0 EBX bit 5; for AVX-512 `(XCR0 & 0xE6) == 0xE6`. [[cpu_has]] does all of it: see [[CPU Feature Detection]].
- `xsetbv` (writing XCR0) is privileged: only the kernel can change which state is saved.
- On Linux, `/proc/cpuinfo` hides `avx` and later flags if the kernel does not enable their state, so it agrees with this check.

## See also
- [[CPUID]], [[CPU Feature Detection]]
- [[AVX and AVX2]], [[AVX-512 Overview]]
- [[simd.inc]]
