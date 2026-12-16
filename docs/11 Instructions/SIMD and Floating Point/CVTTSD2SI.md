---
tags: [instruction, group/sse-conversion]
aliases: [CVTSD2SI, CVTTSS2SI, CVTSS2SI]
---
# CVTTSD2SI

Convert a double to a signed integer in a general-purpose register. `cvttsd2si` **truncates** toward zero (C's `(long)x`); `cvtsd2si` **rounds** using the MXCSR rounding mode (round to nearest, ties to even, by default; C's `lrint`). `cvttss2si` and `cvtss2si` convert from a float. Out-of-range values and NaN give the "integer indefinite" value `0x8000…`.

**Forms:** `cvttsd2si r32, xmm/m64` · `cvttsd2si r64, xmm/m64` · the same for `cvtsd2si`; `cvttss2si`, `cvtss2si` with `xmm/m32` · VEX: `vcvttsd2si`… · **Extension:** SSE2 (`ss`: SSE)

## Operation
```text
cvttsd2si r, src:  r := TruncateTowardZero(src[63:0])
cvtsd2si  r, src:  r := Round(src[63:0], MXCSR.RC)
if src is NaN or ±inf or the result does not fit in r:
    r := 0x80000000 (r32) or 0x8000000000000000 (r64);  MXCSR.IE := 1
r32 destination: bits 63:32 of the 64-bit register are zeroed
```

## Flags
No `rflags` bits change. MXCSR: IE (invalid: NaN, overflow), PE (inexact: there was a fraction).

## Examples
Checked on this machine (program in [[Conversion Instructions]]):

| Value | `cvttsd2si` | `cvtsd2si` |
|---|---|---|
| 2.5 | 2 | 2 (tie: to even) |
| −2.5 | −2 | −2 |
| 2.7 | 2 | 3 |
| −2.7 | −2 | −3 |
| 3.5 | 3 | 4 (tie: to even) |
| 1e19 | `0x8000000000000000` | same |
| NaN | `0x8000000000000000` (`0x80000000` for `r32`) | same |

```nasm
    cvttsd2si rax, xmm0         ; (long)x
    cvttsd2si eax, xmm0         ; (int)x
    cvtsd2si rax, xmm0          ; lrint(x): nearest, ties to even
```

Rounding half away from zero (C's `lround`) is not an instruction: round with [[ROUNDSD]] as described there, then convert. (Adding 0.5 and truncating is wrong for 0.49999999999999994, whose sum with 0.5 rounds up to 1.0.)

## Notes
- The integer indefinite value is also the legitimate result −2⁶³ (or −2³¹), so it cannot be told apart from a real result without checking the input range (or MXCSR.IE).
- In C, converting an out-of-range double to an integer is undefined behaviour; on x86-64 it produces this value.
- `cvtsd2si` with a modified MXCSR rounding mode gives floor/ceil/trunc conversions ([[SSE and SSE2 Overview#MXCSR - the SSE control and status register]] shows all four modes).
- For unsigned 64-bit results see [[Conversion Instructions#Unsigned 64-bit integers]].
- Packed versions: `cvttpd2dq`, `cvttps2dq`, `cvtps2dq`.
- [[ccallf]]'s documentation uses `cvttsd2si rax, xmm0` to get an integer back from a C function returning `double`.

## See also
- [[CVTSI2SD]], [[ROUNDSD]], [[CVTSD2SS]]
- [[Conversion Instructions]]
- [[Doubles and SSE Registers]]
