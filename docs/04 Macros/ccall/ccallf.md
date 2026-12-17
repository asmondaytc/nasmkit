---
tags: [macro, layer/ccall]
layer: "[[ccall.inc]]"
---
# ccallf

Call a C function that takes `double` arguments: up to six integer or pointer arguments in `rdi`…`r9` plus up to eight doubles in `xmm0`…`xmm7`. Use it for Cairo drawing, libm (`sqrt`, `sin`, `pow`) and `printf("%f")`.

## Syntax
```nasm
ccallf FUNC, {INT1, ..., INT6}, {DBL1, ..., DBL8}
```
Both brace groups are always present; either may be empty: `{}`.

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FUNC` | the function to call | `extern` label, or a pointer in `rbx`, `r10` or `r12`–`r15` (not `rax`, `r11` or an argument register) |
| `{INT…}` | integer and pointer arguments, in the order they appear in the prototype, 0 to 6 | as for [[ccall]]: register, immediate, label, `qword [mem]`; **not `r11`** |
| `{DBL…}` | double arguments, in prototype order, 0 to 8 | a literal or `%define`d constant **with a decimal point** (`1.0`, `-0.5`, `M_PI`); an `xmm` register (`xmm3`); a `qword [mem]` holding a double |

C counts integer and floating-point arguments separately. For `void cairo_arc(cairo_t *cr, double xc, double yc, double r, double a1, double a2)`, `cr` is the first integer argument and `xc` the first double, so the call is `ccallf cairo_arc, {r12}, {xc, yc, r, a1, a2}`. Integers and doubles mixed in any order in the C prototype still split this way.

## Result
- A `double` result is in `xmm0`. Convert it to an integer with `cvttsd2si rax, xmm0` (truncates) or `cvtsd2si rax, xmm0` (rounds).
- An integer or pointer result is in `rax`.
- `eax` holds the number of doubles before the call (that is how variadic functions learn it); after the call it holds the result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm15, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

All `xmm` registers are caller-saved in the System V ABI. Keep a double you need after a call in memory, or in a callee-saved integer register as raw bits (`movq r12, xmm0`).

## Example
```nasm
; ccallf_ex.asm - double arguments and results with libm
; nk-libs: -lm
%include "ccall.inc"

extern printf, hypot, sqrt

%define SIDE 4.0

section .rodata
cstr fmt_hyp,  "hypot(3, 4) = %.3f", 10
cstr fmt_sqrt, "sqrt(%ld) = %.6f", 10
cstr fmt_mix,  "%s: %d x %.2f = %.2f", 10
cstr item,     "apples"

section .data
price: dq 0.35                  ; a double in memory

section .text
global main
cfunc main
    ccallf hypot, {}, {3.0, SIDE}       ; result in xmm0
    ccallf printf, {fmt_hyp}, {xmm0}

    mov rbx, 2
    cvtsi2sd xmm0, rbx                  ; integer -> double
    ccallf sqrt, {}, {xmm0}
    ccallf printf, {fmt_sqrt, rbx}, {xmm0}

    mov r12, 12
    cvtsi2sd xmm1, r12
    mulsd xmm1, [price]                 ; xmm1 = 12 * 0.35
    ccallf printf, {fmt_mix, item, r12}, {qword [price], xmm1}
    xor eax, eax
cret
```
The `; nk-libs: -lm` line makes `nkbuild` link libm ([[Building with nkbuild#Linking rules]]).
```text
hypot(3, 4) = 5.000
sqrt(2) = 1.414214
apples: 12 x 0.35 = 4.20
```

Cairo, from a `draw` handler where `r12` holds the `cairo_t*`:
```nasm
    ccallf cairo_set_source_rgb, {r12}, {1.0, 0.5, 0.0}
    ccallf cairo_arc, {r12}, {qword [center_x], qword [center_y], 20.0, 0.0, M_TWO_PI}
    ccall cairo_fill, r12
```

## Notes
- **Write the decimal point.** `3` is an integer token, and the macro rejects it with `error: expecting floating-point number`. Write `3.0`. The same applies to `%define` constants used as doubles: `%define SCALE 2.0`, not `2`. A negative literal is fine: `-0.5`, and so is `-SCALE`.
- **A plain label is not a double.** `{price}` would pass the *address* of `price`, so `ccallf` refuses it at assembly time:
  ```text
  prog.asm:8: error: ccallf: double argument price must be a literal with a decimal point, an xmm register or qword [memory]
  ```
  Write `{qword [price]}`.
- **`[price]` without `qword`** fails with `expecting floating-point number`. Always write the size.
- **`xmm` arguments in any order are safe.** `{xmm1, xmm0}` swaps them correctly: every double is pushed before any `xmm` register is loaded.
- **`r11` is scratch.** The macro loads literal doubles through `r11` before loading the integer arguments, so an integer argument in `r11` is overwritten. Doubles in `xmm` registers or memory do not touch `r11`.
- **Integer conversions:** `cvtsi2sd xmm0, rax` turns a signed 64-bit integer into a double; `cvttsd2si rax, xmm0` goes back. See [[Doubles and SSE Registers]].
- **`float` (single precision) parameters** are not supported: `ccallf` always passes 64-bit doubles. For a `float` parameter, load the register yourself with `cvtsd2ss` and use [[ccall_raw]].
- **Limits:** 6 integer and 8 double arguments. More of either would go on the stack, which `ccallf` does not do.
- The same rules as [[ccall]] apply: `global main`, NUL-terminated strings, no `rsp`-relative operands.

## Under the hood
```nasm
    ; ccallf printf, {fmt_mix, item, r12}, {qword [price], xmm1}  expands to:
    push qword [price]          ; doubles first, onto the stack
    sub rsp, 8
    movsd [rsp], xmm1
    push fmt_mix                ; then the integer arguments
    push item
    push r12
    pop rdx
    pop rsi
    pop rdi
    movsd xmm1, [rsp]           ; doubles popped into xmm1, xmm0
    add rsp, 8
    movsd xmm0, [rsp]
    add rsp, 8
    ; ccall_raw printf, 2: align, mov eax, 2, call, restore
```
A literal is pushed as its IEEE 754 bit pattern: `mov r11, __?float64?__(0.5)` then `push r11`. How each double argument is classified: an `xmm0`–`xmm15` name is stored with `movsd`; text starting with an identifier must start with `qword` (anything else, such as a bare label, is an `%error`) and is pushed; everything else is treated as a floating-point literal.

## See also
- [[ccall]]: integer and pointer arguments only
- [[ccall_raw]]: for `float` arguments or hand-loaded registers
- [[Doubles and SSE Registers]]
- [[Cairo Constants]]: `M_PI`, `M_TWO_PI`
- [[Recipe - Drawing with Cairo]]
- [[Example - paint]]
- [[ccall.inc]]
