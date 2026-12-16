---
tags: [nasm, reference]
---
# Floating-point Constants

NASM converts floating-point literals to IEEE 754 bit patterns at assembly time. They can appear in data directives (`dd 1.5`, `dq 3.14`), and, through functions like `__?float64?__()`, as integer immediates. The CPU side (SSE registers and instructions) is covered in [[Doubles and SSE Registers]] and [[SSE and SSE2 Overview]].

## Writing a float literal

A number is a float when it has a **decimal point** or an **exponent**:

```nasm
dd 1.5              ; 00 00 C0 3F
dd 1.               ; 1.0: a trailing point is enough
dd 1e10             ; exponent without a point
dd 1.5e-3
dd 1_000.5          ; underscores allowed
dd 0x1.8p1          ; hex float: 1.5 * 2^1 = 3.0  (p = power of two)
dd 0x1p-1           ; 0.5
dd 0b1.1            ; binary 1.1 = 1.5
dd 0o1.4            ; octal 1.4 = 1.5
dq -1.5             ; unary minus applied to 1.5
```

- `dd 1` is the **integer** 1 (`01 00 00 00`); `dd 1.0` is the float (`00 00 80 3F`). This is why nasmkit's [[ccallf]] insists on `3.0`, not `3`.
- `.5` is not a number: it is a local label (`` symbol `.5' not defined ``). Write `0.5`.
- Floats cannot be used directly as instruction immediates: `mov eax, 1.5` → `error: expression syntax error`. Use the conversion functions below.
- Floats cannot take part in arithmetic: `dd 1.5 * 2` → `` comma expected after operand, got `*' ``. Write the computed value.

## Sizes

| Directive | Format | Bytes for 0.1 |
|---|---|---|
| `db` | 8-bit float (1.4.3) | `1D` |
| `dw` | IEEE half precision | `66 2E` |
| `dd` | single precision (float) | `CD CC CC 3D` |
| `dq` | double precision (double) | `9A 99 99 99 99 99 B9 3F` |
| `dt` | x87 80-bit extended | `CD CC CC CC CC CC CC CC FB 3F` |
| `do` | IEEE quad precision (128-bit) | 16 bytes |
| `dy`, `dz` | none: `no 256-bit floating-point format supported` | |

`%use fp` adds `bf16 1.5, 2.0` for bfloat16 data (`C0 3F 00 40`).

## Floats as integers: the conversion functions

These functions return the bit pattern of a float as an integer, usable anywhere an integer is:

| Function | Result size |
|---|---|
| `__?float8?__(x)` | 8 bits |
| `__?float16?__(x)` | 16 bits |
| `__?bfloat16?__(x)` | 16 bits (bfloat16) |
| `__?float32?__(x)` | 32 bits |
| `__?float64?__(x)` | 64 bits |
| `__?float80m?__(x)`, `__?float80e?__(x)` | mantissa (64 bits) and exponent (16 bits) of an 80-bit value |
| `__?float128l?__(x)`, `__?float128h?__(x)` | low and high 64 bits of a 128-bit value |

```nasm
        mov rax, __?float64?__(3.14)     ; 48 B8 1F 85 EB 51 B8 1E 09 40
        mov eax, __float32__(1.5)        ; B8 00 00 C0 3F  (old spelling)
        movq xmm0, rax                   ; now xmm0 holds 3.14
```

The old names (`__float64__`) are aliases. `%use fp` adds short names: `float32(x)`, `float64(x)`…

nasmkit's [[ccallf]] uses this to pass a literal double to C without a data label:

```nasm
      mov r11, __?float64?__(%1)        ; literal / constant
      push r11
```

## Special values

| Name | `dq` bytes | Meaning |
|---|---|---|
| `__?Infinity?__` | `00 00 00 00 00 00 F0 7F` | +∞ (`-__?Infinity?__` gives −∞, `…F0 FF`) |
| `__?QNaN?__` (also `__?NaN?__`) | `00 00 00 00 00 00 F8 7F` | quiet NaN |
| `__?SNaN?__` | `01 00 00 00 00 00 F0 7F` | signalling NaN |

The names are case-insensitive (`__?infinity?__` works); the old `__Infinity__` style also works. With `%use fp`: `Inf`, `NaN`, `QNaN`, `SNaN`.

## Precision, rounding, warnings

- Literals are rounded to nearest by default. `float up`, `float down`, `float zero`, `float near` change the rounding of later constants; `float daz` flushes denormals to zero; `float default` resets. Example: `dd 0.1` is `CD CC CC 3D` normally, `CC CC CC 3D` after `float zero`. This affects only assembly-time conversion, never the CPU's MXCSR.
- Too large: `dd 3.4e39` → `warning: overflow in floating-point constant [-w+float-overflow]` and +∞.
- Too small: `dd 1.0e-50` → 0, warning only with `-w+float-underflow`: `underflow in floating-point constant`.
- Denormal: `dd 1.0e-40` → `C2 16 01 00`, warning only with `-w+float-denorm`: `denormal floating-point constant`.
- More than 52 significant digits: `warning: floating-point constant significand contains more than 52 digits [-w+float-toolong]`. Extra digits are ignored.
- `0.1` is not exact in binary in any format; `dq 0.1` is the nearest double. See [[Scalar Floating-Point Arithmetic]].

## A complete example

```nasm
; floats.asm - floating-point constants in data and immediates
%include "io.inc"

%define PI 3.141592653589793           ; a float literal needs a decimal point

section .rodata
radius:  dq 2.5                        ; IEEE double in memory
pi:      dq PI
scale:   dq 1000.0
inf:     dq __?Infinity?__

section .text
global _start
_start:
        movsd   xmm0, [radius]
        mulsd   xmm0, xmm0              ; r*r
        mulsd   xmm0, [pi]              ; pi*r*r = 19.634954...
        mulsd   xmm0, [scale]           ; in thousandths
        cvttsd2si rax, xmm0             ; truncate to integer
        print_udec rax                  ; 19634
        print_nl

        mov     rax, __?float64?__(0.5) ; a double as a 64-bit integer pattern
        movq    xmm1, rax
        addsd   xmm1, xmm1              ; 1.0
        cvttsd2si rax, xmm1
        print_udec rax                  ; 1
        print_nl

        mov     rax, [inf]
        print_hex rax                   ; 0x7ff0000000000000
        print_nl
        sys_exit 0
```
```text
19634
1
0x7ff0000000000000
```

Instructions used: [[MOVSD]], [[MULSD]], [[ADDSD]], [[CVTTSD2SI]], [[MOVQ]]. C functions called through [[ccall]] may change any xmm register: see [[Doubles and SSE Registers]].

## See also
- [[Doubles and SSE Registers]]
- [[Data Definition Pseudo-instructions]]
- [[Numbers Characters and Strings]]
- [[Sections and Directives#float]]
- [[x87 FPU]]: 80-bit `dt` values
