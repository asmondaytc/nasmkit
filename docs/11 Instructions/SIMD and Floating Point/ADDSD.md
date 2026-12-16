---
tags: [instruction, group/sse-arithmetic]
aliases: [ADDSS]
---
# ADDSD

Add two scalar doubles: `xmm1 = xmm1 + src` in the low 64 bits. `addss` does the same for floats (low 32 bits).

**Forms:** `addsd xmm1, xmm2/m64` · `addss xmm1, xmm2/m32` · VEX: `vaddsd xmm1, xmm2, xmm3/m64` · `vaddss` · **Extension:** SSE2 (`addss`: SSE; VEX: AVX)

## Operation
```text
addsd:   xmm1[63:0] := round(xmm1[63:0] + src[63:0]);   xmm1[127:64] unchanged
addss:   xmm1[31:0] := round(xmm1[31:0] + src[31:0]);   xmm1[127:32] unchanged
vaddsd xmm1, xmm2, xmm3:  xmm1[63:0] := xmm2[63:0] + xmm3[63:0]; xmm1[127:64] := xmm2[127:64]; bits 255:128 := 0
round() uses the MXCSR rounding mode (default: nearest, ties to even)
```

## Flags
No `rflags` bits change. MXCSR may get: IE (`inf + -inf`, signaling NaN), DE (denormal operand), OE, UE, PE (inexact).

## Examples
```nasm
; addsd.asm - add 0.1 ten times and compare with 1.0
%include "ccall.inc"
extern printf

section .rodata
tenth:  dq 0.1
one:    dq 1.0
cstr fmt_sum, "sum = %.17g", 10
cstr fmt_eq,  "sum == 1.0 ? %s", 10
cstr yes, "yes"
cstr no,  "no"

section .text
global main
cfunc main
    xorpd xmm0, xmm0                ; sum = 0.0
    mov ecx, 10
.loop:
    addsd xmm0, [tenth]             ; sum += 0.1
    dec ecx
    jnz .loop
    movq rbx, xmm0                  ; keep the bits: printf destroys xmm0
    ccallf printf, {fmt_sum}, {xmm0}

    movq xmm0, rbx
    lea rsi, [no]
    lea rax, [yes]
    ucomisd xmm0, [one]
    cmove rsi, rax                  ; equal: ZF=1 (a NaN would also set ZF; not possible here)
    ccall printf, fmt_eq, rsi
    xor eax, eax
cret
```
```text
sum = 0.99999999999999989
sum == 1.0 ? no
```

0.1 is not exactly representable in binary; each addition rounds, and the errors accumulate to one unit in the last place below 1.0. Compare doubles with a tolerance, or count with integers and convert.

Special cases (checked in gdb):
```nasm
    movsd xmm0, [inf]           ; inf: dq __?Infinity?__
    addsd xmm0, [ninf]          ; inf + -inf = NaN (and MXCSR.IE set)
```
| `a` | `b` | `a + b` |
|---|---|---|
| x | NaN | NaN |
| +∞ | −∞ | NaN (invalid) |
| +∞ | finite | +∞ |
| −0.0 | −0.0 | −0.0 |
| +0.0 | −0.0 | +0.0 (−0.0 when rounding toward −∞) |
| 1e308 | 1e308 | +∞ (overflow) |

## Notes
- The memory operand is 8 bytes (`m64`) at any alignment; NASM accepts `[x]` or `qword [x]`.
- Large and small values: adding 1.0 to 1e16 has no effect, since doubles near 1e16 are 2 apart. Sum small values first, or use compensated (Kahan) summation, or [[FMA Instructions]].
- Latency about 3 cycles on current CPUs, two per cycle. A long chain of dependent `addsd` (a sum) is latency-bound: split it into several partial sums.
- Packed versions: [[ADDPS]] (`addpd`, `addps`).

## See also
- [[SUBSD]], [[MULSD]], [[DIVSD]]
- [[Scalar Floating-Point Arithmetic]]
- [[ADDPS]], [[FMA Instructions]]
- [[Doubles and SSE Registers]]
