---
tags: [macro, layer/random]
layer: "[[random.inc]]"
---
# rand_double

Return a random double in `[0, 1)`: in `xmm0` for arithmetic, and its bit pattern in `rax` for [[print]] or for storing.

## Syntax
```nasm
rand_double
```

## Parameters
None.

## Result
- `xmm0` = uniform random double, 0.0 ≤ x < 1.0, with 53 random bits (every representable multiple of 2⁻⁵³ equally likely).
- `rax` = the same value's 64-bit pattern (`movq rax, xmm0`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0, xmm1
- **Preserves:** rbx, rbp, r12–r15, xmm2–xmm15

## Example
From [[rand]]:
```nasm
    rand_double
    print "rand_double: %f\n", rax
```
```text
rand_double: 0.520437
```
A random point for drawing, `x` in `[0, 640)`:
```nasm
    rand_double
    mov rax, 640
    cvtsi2sd xmm1, rax
    mulsd xmm0, xmm1            ; xmm0 = 0 .. 639.999…
```

## Notes
- The value is built as `(rand >> 11) * 2^-53`, so 1.0 itself never comes out.
- Pass it to C or Cairo with [[ccallf]]: `ccallf cairo_move_to, {r12}, {xmm0, xmm1}`.

## See also
- [[rand]], [[rand_range]], [[Doubles and SSE Registers]]
