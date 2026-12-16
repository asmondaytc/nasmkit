---
tags: [instruction, group/avx]
---
# VZEROUPPER

Zero the upper halves (bits 255:128) of all `ymm` registers, leaving the `xmm` parts unchanged. Execute it after 256-bit AVX code and before running legacy (non-VEX) SSE instructions or calling functions that might, to avoid the SSE/AVX transition penalty. `vzeroall` zeroes the whole registers.

**Forms:** `vzeroupper` · `vzeroall` · no operands · **Extension:** AVX

## Operation
```text
vzeroupper:  for i in 0..15:  ymm[i][255:128] := 0        (on AVX-512 CPUs: zmm[i][511:128] := 0; zmm16-31 untouched)
vzeroall:    for i in 0..15:  ymm[i] := 0
```

## Flags
Not affected.

## Examples
Checked in gdb:
```nasm
    vpcmpeqd ymm3, ymm3, ymm3   ; all 256 bits set
    vzeroupper
    ; p/x $ymm3.v4_int64 = {0xffffffffffffffff, 0xffffffffffffffff, 0x0, 0x0}
```

The usual place, before a call to C (from [[AVX and AVX2]]):
```nasm
    vmovapd [out + 32], ymm1
    vzeroupper                  ; before calling non-AVX code
    ccallf printf, {fmt_d}, {qword [out], qword [out+8], ...}
```

## Why it exists

Legacy SSE instructions write only the low 128 bits of a register and must leave bits 255:128 unchanged ([[SSE and SSE2 Overview#Two encodings - legacy SSE and VEX]]). When those upper bits hold data, the CPU has to preserve and merge them:

- Intel Sandy Bridge to Broadwell: switching from 256-bit AVX code with dirty upper halves to legacy SSE saves the upper halves (and restores them on the next AVX instruction), costing tens of cycles each time.
- Intel Skylake and later: each legacy SSE instruction gets a false dependency on the full register, slowing loops down.
- AMD Zen: the penalty is small. On this Zen 3, a loop of legacy `addps` instructions ran at the same speed (about 2.5–2.9 TSC ticks per iteration of 4 instructions) with dirty and with clean upper halves.

The upper halves are "clean" after `vzeroupper`, after `vzeroall`, or when only VEX.128 and legacy instructions have touched the registers since. The System V ABI expects them to be clean at function calls and returns; compilers emit `vzeroupper` before every call and `ret` in functions that use `ymm` registers. Do the same: your code may run on Intel CPUs, and C libraries (glibc, GTK, SDL2) may contain legacy SSE code.

## Notes
- It does not affect `xmm` values, so a `double` return value in `xmm0` survives it: place it right before `ret` too.
- It is cheap (one or a few micro-operations on current CPUs). There is no reason to skip it.
- Not needed after code that uses only `xmm` registers (128-bit VEX or legacy SSE) and never `ymm`.
- AVX-512: also needed after using `zmm0`–`zmm15`; code that uses only `zmm16`–`zmm31` leaves no dirty upper state.
- `vzeroall` is rarely useful: it also destroys the low halves.

## See also
- [[AVX and AVX2]]
- [[SSE and SSE2 Overview]]
- [[AVX-512 Overview]]
- [[Registers and Calling Conventions]]
