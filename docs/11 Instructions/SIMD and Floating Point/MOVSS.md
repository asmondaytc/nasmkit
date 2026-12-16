---
tags: [instruction, group/sse-move]
---
# MOVSS

Move a scalar float (32 bits): load it into the low lane of an `xmm` register, store it, or copy it between registers. The single-precision version of [[MOVSD]], with the same two behaviours.

**Forms:** `movss xmm, m32` · `movss m32, xmm` · `movss xmm, xmm` · VEX: `vmovss xmm, m32` · `vmovss m32, xmm` · `vmovss xmm1, xmm2, xmm3` · **Extension:** SSE (VEX: AVX)

## Operation
```text
movss xmm1, m32:     xmm1[31:0] := m32;        xmm1[127:32] := 0      (load zeroes the rest)
movss m32, xmm1:     m32 := xmm1[31:0]
movss xmm1, xmm2:    xmm1[31:0] := xmm2[31:0]; xmm1[127:32] unchanged (copy merges)
vmovss xmm1, xmm2, xmm3:  xmm1[31:0] := xmm3[31:0]; xmm1[127:32] := xmm2[127:32]; bits 255:128 := 0
```

## Flags
Not affected.

## Examples
```nasm
; four: dd 1.0, 2.0, 3.0, 4.0   (16-byte aligned)
    movaps xmm0, [four]         ; xmm0 = {1, 2, 3, 4}
    movss xmm1, [four + 12]     ; xmm1 = {4, 0, 0, 0}   load: upper lanes zeroed
    movss xmm0, xmm1            ; xmm0 = {4, 2, 3, 4}   copy: upper lanes kept
```
Checked in gdb with `p $xmm0.v4_float`.

Converting a `float` from a C structure to a double for printing:
```nasm
    movss xmm0, [rbx + 4]       ; a float field
    cvtss2sd xmm0, xmm0         ; float -> double
    ccallf printf, {fmt}, {xmm0}
```

## Notes
- `float` data must be loaded with `movss`, never `movsd`: a double load reads 8 bytes and misinterprets them. C passes `float` arguments to non-variadic functions as 32-bit values in `xmm` registers, and to variadic functions (`printf`) promoted to double.
- [[ccallf]] always passes 64-bit doubles. For a C function with a `float` parameter, load it with `movss` or `cvtsd2ss` and call with [[ccall_raw]].
- `movss xmm1, xmm2` as a merge is a useful lane-0 insert; as a plain copy prefer `movaps xmm1, xmm2`.
- `vmovss xmm1, xmm2, xmm3` builds a register from two sources in one instruction.
- No alignment requirement.

## See also
- [[MOVSD]], [[MOVAPS]], [[CVTSD2SS]]
- [[SSE Data Movement]]
- [[Scalar Floating-Point Arithmetic]]
