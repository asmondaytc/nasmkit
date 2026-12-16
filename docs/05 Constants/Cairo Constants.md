---
tags: [constants]
source: include/gtk.inc
---
# Cairo Constants

Line styles, image formats and the value of π for Cairo drawing, defined in [[gtk.inc]].

## Line caps and joins
| Name | Value | Used with | Effect |
|---|---|---|---|
| `CAIRO_LINE_CAP_BUTT` | 0 | `cairo_set_line_cap` | line ends exactly at its end point (the default) |
| `CAIRO_LINE_CAP_ROUND` | 1 | `cairo_set_line_cap` | rounded ends; a zero-length line draws a dot |
| `CAIRO_LINE_JOIN_ROUND` | 1 | `cairo_set_line_join` | rounded corners between segments |

Other values, not named in `gtk.inc`: cap `2` square; join `0` miter (the default), `2` bevel.

## Image formats
| Name | Value | Meaning |
|---|---|---|
| `CAIRO_FORMAT_ARGB32` | 0 | 32 bits per pixel with alpha, for `cairo_image_surface_create` |

## Angles
Cairo angles are in radians, and these are **double** constants for [[ccallf]] (they contain a decimal point, so `ccallf` accepts them directly).

| Name | Value | Meaning |
|---|---|---|
| `M_PI` | 3.14159265358979323846 | π: half a turn |
| `M_TWO_PI` | 6.28318530717958647692 | 2π: a full circle |

```nasm
    ccallf cairo_arc, {r12}, {100.0, 100.0, 40.0, 0.0, M_TWO_PI}  ; full circle
    ccallf cairo_rotate, {r12}, {-M_PI}                           ; turn half way back
```

They are text substitutions, not numbers NASM can do arithmetic on in integer expressions. For π/2, define another constant: `%define M_HALF_PI 1.57079632679489661923`.

## Example
Cairo can draw into an image in memory and save it as a PNG, with no window and no display. This program runs anywhere:
```nasm
; cairo_png.asm - draw into an image surface and save it as PNG (no window)
%include "gtk.inc"

extern printf

cstr out_name, "circle.png"
cstr fmt_done, "wrote circle.png, status %d", 10

section .text
global main
cfunc main
    ccall cairo_image_surface_create, CAIRO_FORMAT_ARGB32, 200, 200
    mov r12, rax                                    ; r12 = surface
    ccall cairo_create, r12
    mov r13, rax                                    ; r13 = cairo_t

    ccallf cairo_set_source_rgb, {r13}, {1.0, 1.0, 1.0}
    ccall cairo_paint, r13
    ccallf cairo_set_source_rgb, {r13}, {0.85, 0.15, 0.15}
    ccallf cairo_set_line_width, {r13}, {8.0}
    ccall cairo_set_line_cap, r13, CAIRO_LINE_CAP_ROUND
    ccallf cairo_arc, {r13}, {100.0, 100.0, 70.0, 0.0, M_PI}  ; lower half
    ccall cairo_stroke, r13

    ccall cairo_surface_write_to_png, r12, out_name ; eax = 0 on success
    ccall printf, fmt_done, rax
    ccall cairo_destroy, r13
    ccall cairo_surface_destroy, r12
    xor eax, eax
cret
```
```text
wrote circle.png, status 0
```
`circle.png` is a 200×200 white image with a thick red half circle, open side up: angles run clockwise because y grows downwards, so 0 to π passes through the bottom.

## See also
- [[gtk.inc]]: the Cairo functions declared there
- [[ccallf]]
- [[Recipe - Drawing with Cairo]]
- [[Example - paint]]
- [[GTK and GDK Constants]]
