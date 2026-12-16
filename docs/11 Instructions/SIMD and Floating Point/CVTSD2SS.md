---
tags: [instruction, group/sse-conversion]
aliases: [CVTSS2SD]
---
# CVTSD2SS

Convert a double to a float (`cvtsd2ss`, rounding to 24 significant bits) or a float to a double (`cvtss2sd`, always exact). The result goes into the low lane of the destination; the rest of the register is kept.

**Forms:** `cvtsd2ss xmm1, xmm2/m64` · `cvtss2sd xmm1, xmm2/m32` · VEX: `vcvtsd2ss xmm1, xmm2, xmm3/m64` · `vcvtss2sd` · **Extension:** SSE2 (VEX: AVX)

## Operation
```text
cvtsd2ss: xmm1[31:0] := RoundToFloat(src[63:0]) (MXCSR.RC);  xmm1[127:32] unchanged
cvtss2sd: xmm1[63:0] := ToDouble(src[31:0]) (exact);          xmm1[127:64] unchanged
```

## Flags
No `rflags` bits change. `cvtsd2ss`: MXCSR OE (too large: result is ±inf), UE, PE, IE (signaling NaN), DE. `cvtss2sd`: IE (signaling NaN), DE.

## Examples
```nasm
    ; printf("%f") needs a double: widen a float first
    movss xmm0, [f]
    cvtss2sd xmm0, xmm0
    ccallf printf, {fmt}, {xmm0}

    ; store a double as a float
    cvtsd2ss xmm1, xmm0
    movss [g], xmm1
```

Precision, from the program in [[Conversion Instructions]]:
```text
0.1 as double = 0.10000000000000000555
0.1 as float  = 0.10000000149011611938
```
And checked in gdb: `cvtsd2ss xmm1, [huge]` with `huge: dq 1e300` gives `inf` (a float's maximum is about 3.4e38).

## Notes
- Widening a float to double is exact, but it does not recover digits: the float `0.1f` becomes `0.10000000149011612`, not `0.1`.
- C passes `float` to variadic functions such as `printf` as a double, so convert before calling.
- Packed: `cvtps2pd` (low 2 floats → 2 doubles), `cvtpd2ps`. Half precision: `vcvtph2ps`/`vcvtps2ph` (F16C), see [[Conversion Instructions]].
- `cvtsd2ss xmm0, xmm0` depends on the old upper bits of `xmm0`; that matters only for latency in tight loops.

## See also
- [[MOVSS]], [[CVTSI2SD]], [[CVTTSD2SI]]
- [[Conversion Instructions]]
- [[Scalar Floating-Point Arithmetic#Precision]]
