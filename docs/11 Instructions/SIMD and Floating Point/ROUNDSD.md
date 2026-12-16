---
tags: [instruction, group/sse-conversion]
aliases: [ROUNDSS]
---
# ROUNDSD

Round a scalar double to an integral value, keeping it a double: floor, ceiling, truncation or round-to-nearest-even, chosen by an immediate. `roundss` does the same for a float. (SSE4.1; before it, rounding needed a convert to integer and back.)

**Forms:** `roundsd xmm1, xmm2/m64, imm8` · `roundss xmm1, xmm2/m32, imm8` · VEX: `vroundsd xmm1, xmm2, xmm3/m64, imm8` · packed: `roundpd`, `roundps` · **Extension:** SSE4.1 (VEX: AVX)

## Operation
```text
mode := imm8[2] ? MXCSR.RC : imm8[1:0]
xmm1[63:0] := RoundToIntegral(src[63:0], mode)
xmm1[127:64] unchanged
if imm8[3] = 1: do not set MXCSR.PE (precision exception) even if the value changed
```

| imm8 | Bits 3..0 | Rounds | C equivalent |
|---|---|---|---|
| 0 | `0000` | to nearest, ties to even | `nearbyint` / `rint` (default mode), `roundeven` |
| 1 | `0001` | down, toward −∞ | `floor` |
| 2 | `0010` | up, toward +∞ | `ceil` |
| 3 | `0011` | toward zero | `trunc` |
| 4 | `0100` | MXCSR.RC (whatever mode is set) | `rint` |
| 8–11 | `1xxx` | as 0–3, without setting MXCSR.PE | what gcc uses for `floor`, `ceil`, `trunc` |
| 12 | `1100` | MXCSR mode, without PE | `nearbyint` |

## Flags
No `rflags` bits change. MXCSR: IE (signaling NaN), PE (unless imm8 bit 3 is set).

## Examples
```nasm
; round.asm - roundsd with each rounding-mode immediate
%include "ccall.inc"
extern printf

section .rodata
cstr hdr, "  value   imm 0   imm 1   imm 2   imm 3   imm 4", 10
cstr fmt, "%7.2f %7.1f %7.1f %7.1f %7.1f %7.1f", 10
vals:   dq 2.5, 3.5, -2.5, 2.7, -2.7, -0.3
nvals   equ ($ - vals) / 8

section .text
global main
cfunc main
    ccall printf, hdr
    xor ebx, ebx
.loop:
    movsd xmm0, [vals + rbx*8]
    roundsd xmm1, xmm0, 0           ; nearest, ties to even
    roundsd xmm2, xmm0, 1           ; down (floor)
    roundsd xmm3, xmm0, 2           ; up (ceil)
    roundsd xmm4, xmm0, 3           ; toward zero (trunc)
    roundsd xmm5, xmm0, 4           ; use MXCSR.RC (default: nearest)
    ccallf printf, {fmt}, {xmm0, xmm1, xmm2, xmm3, xmm4, xmm5}
    inc ebx
    cmp ebx, nvals
    jb .loop
    xor eax, eax
cret
```
```text
  value   imm 0   imm 1   imm 2   imm 3   imm 4
   2.50     2.0     2.0     3.0     2.0     2.0
   3.50     4.0     3.0     4.0     3.0     4.0
  -2.50    -2.0    -3.0    -2.0    -2.0    -2.0
   2.70     3.0     2.0     3.0     2.0     3.0
  -2.70    -3.0    -3.0    -2.0    -2.0    -3.0
  -0.30    -0.0    -1.0    -0.0    -0.0    -0.0
```

Notes on the output: 2.5 and −2.5 round to the even neighbour (2 and −2), 3.5 to 4. Rounding −0.3 to nearest, up or toward zero gives −0.0, which `printf` shows as `-0.0`.

## Notes
- The result is still a double. To get an integer afterwards use `cvttsd2si` ([[CVTTSD2SI]]), which is then exact.
- C's `round()` (halfway cases away from zero) has no mode. Do it exactly: `t = trunc(x)` (mode 3), then if `|x − t| >= 0.5` add ±1 to `t` (the subtraction is exact). The shortcut `trunc(x + 0.5)` is wrong for 0.49999999999999994, where the addition rounds up to 1.0. Or call libm's `round` with [[ccallf]].
- NaN and infinity pass through unchanged; values already integral (all doubles ≥ 2⁵² in magnitude) are returned unchanged.
- Requires SSE4.1. Every x86-64 CPU since about 2008 has it, but check with CPUID for portable code ([[CPU Feature Detection]]).
- `roundpd`/`roundps` round every lane with the same immediate; AVX `vroundpd ymm` does 4 doubles.

## See also
- [[CVTTSD2SI]], [[CVTSI2SD]]
- [[Conversion Instructions]]
- [[SSE and SSE2 Overview#MXCSR - the SSE control and status register]]
