---
tags: [example, layer/gtk, layer/ccall, cairo]
source: examples/paint.asm
---
# Example - paint

A small paint program: draw with the left mouse button, change colour with the right button, change the brush size with the mouse wheel, and empty the canvas with the Clear button. GTK provides the window and mouse events; Cairo draws the strokes.

**Shows:** a `GtkDrawingArea` and its `"draw"` signal, mouse events (`button-press-event`, `motion-notify-event`, `scroll-event`), reading `double` fields out of GDK event structures, passing doubles to Cairo with [[ccallf]], a `struc` for records, a colour table of doubles, callbacks with [[cfunc]] that return a `gboolean`.

## Build and run

```sh
make run-paint
# or
tools/nkbuild examples/paint.asm && examples/build/paint
```

F5 in Lite XL works too. An 800 x 600 window opens with a white canvas and a Clear button underneath.

| Mouse | Does |
|---|---|
| left button drag | draw |
| left click | a dot |
| right click | next colour (ink, red, green, blue, orange, purple) |
| wheel up / down | brush 1 px thicker / thinner (1-60, starts at 6) |

`make test` checks it without opening the window: under gdb it feeds a fake press at (10, 10) and a motion to (90, 50), checks that two points were recorded, and renders `on_draw` into a 100 x 60 PNG ([[Running the Tests]]).

## How it works

Every mouse position while the button is down is appended to a big array of points. A point that starts a stroke also records the colour and width. The `"draw"` handler replays the whole array with Cairo every time GTK asks for a redraw, and the mouse handlers ask for one with `gtk_widget_queue_draw`.

## Key parts of the source

The whole file is `examples/paint.asm` (218 lines).

### The point record
```nasm
%define MAX_POINTS 200000

struc Pt
  .x:     resq 1                ; double
  .y:     resq 1                ; double
  .start: resq 1                ; 0 = continues stroke, else stroke start:
                                ;   bits 0-7 = 1 + color, bits 8+ = width
endstruc

section .bss
points:  resb Pt_size * MAX_POINTS
npoints: resq 1
```
`struc` defines field offsets (`Pt.x` = 0, `Pt.y` = 8, `Pt.start` = 16) and `Pt_size` = 24. The array is 4.8 MB of `.bss`: free in the executable, and the kernel only provides the pages that are touched. The `start` field packs a flag, the colour and the width into one qword; adding 1 to the colour makes it non-zero even for colour 0.

### The palette
```nasm
palette:                        ; r, g, b as doubles
    dq 0.10, 0.10, 0.12         ; ink
    dq 0.85, 0.15, 0.15         ; red
    ...
```
`dq` with a decimal point assembles an IEEE double. Colour `n` starts at `palette + 24*n`.

### Recording a point
```nasm
; add_point(event*, start_flag) - append event's x/y; start_flag 0 or 1+color
add_point:
    mov rax, [npoints]
    cmp rax, MAX_POINTS
    jae .full
    imul rax, rax, Pt_size
    lea rcx, [points]
    add rcx, rax
    mov rax, [rdi + gdk_ev_x]   ; copy the doubles bit for bit
    mov [rcx + Pt.x], rax
    mov rax, [rdi + gdk_ev_y]
    mov [rcx + Pt.y], rax
    mov [rcx + Pt.start], rsi
    inc qword [npoints]
.full:
    ret
```
GDK button and motion events carry the pointer position as doubles at offsets `gdk_ev_x` (24) and `gdk_ev_y` (32) ([[GTK and GDK Constants]]). A double is 8 bytes, so an ordinary `mov` through `rax` copies it without converting. `add_point` is an internal helper, not a C callback, and uses only scratch registers, so it needs no prologue.

### Mouse button
```nasm
; gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer data)
cfunc on_press
    mov r12, rdi
    mov eax, [rsi + gdk_ev_button]
    cmp eax, 3
    je .next_color
    cmp eax, 1
    jne .done
    mov rdi, rsi
    mov rsi, [brush]
    shl rsi, 8
    or rsi, [color]
    inc rsi                     ; start of stroke: width << 8 | (1 + color)
    call add_point
    ccall gtk_widget_queue_draw, r12
    jmp .done
.next_color:
    ...                         ; color = (color + 1) mod NCOLORS
.done:
    mov eax, TRUE               ; handled
cret
```
Event handlers get the widget in `rdi`, the event pointer in `rsi` and the user data in `rdx`. `gdk_ev_button` (offset 52) is 1 for the left button and 3 for the right. Returning `TRUE` in `eax` tells GTK the event was handled. `gtk_widget_queue_draw` does not draw; it schedules a `"draw"` signal for the next frame.

### Motion and scroll
`on_motion` calls `add_point` with a start flag of 0 (continue the stroke). It is only called while button 1 is held, because the drawing area asks for `GDK_BUTTON1_MOTION_MASK` events and not all pointer motion. `on_scroll` reads the direction (a dword at offset 44 of `GdkEventScroll`: 0 up, 1 down) and changes `brush` within 1-60. Offset 44 is defined in `paint.asm` itself, not in [[gtk.inc]].

### Drawing
```nasm
; gboolean on_draw(GtkWidget *w, cairo_t *cr, gpointer data)
cfunc on_draw
    mov r12, rsi                ; r12 = cairo context

    ccallf cairo_set_source_rgb, {r12}, {1.0, 1.0, 0.98}
    ccall cairo_paint, r12
    ccall cairo_set_line_cap, r12, CAIRO_LINE_CAP_ROUND
    ccall cairo_set_line_join, r12, CAIRO_LINE_JOIN_ROUND
    ...
    ; (for a point that starts a stroke:)
    mov rax, r15
    shr rax, 8                  ; width
    cvtsi2sd xmm0, rax
    ccallf cairo_set_line_width, {r12}, {xmm0}
    ...
    ccallf cairo_set_source_rgb, {r12}, {qword [r15], qword [r15 + 8], qword [r15 + 16]}
    ccallf cairo_move_to, {r12}, {qword [rbx + Pt.x], qword [rbx + Pt.y]}
.continue:
    ccallf cairo_line_to, {r12}, {qword [rbx + Pt.x], qword [rbx + Pt.y]}
    ...
    ccall cairo_stroke, r12
    mov eax, FALSE
cret
```
The `"draw"` handler receives a ready `cairo_t*` in `rsi`. Cairo takes coordinates, sizes and colour components as doubles, which travel in `xmm0`-`xmm7`, so these calls use [[ccallf]] `FUNC, {integer args}, {double args}`. The double group accepts:
- literals with a decimal point: `1.0, 0.98`
- `qword [mem]` holding a double: the palette entries and the stored points
- `xmm` registers: the line width, converted from an integer with `cvtsi2sd`

See [[Doubles and SSE Registers]].

The loop walks the points with `rbx` (current) and `r13` (end), keeps a "stroke open" flag in `r14` and works in `r15`: all callee-saved registers, saved by `cfunc`, so they survive every Cairo call. A new stroke first strokes the previous path (`cairo_stroke`), then sets width and colour and moves to its first point. Every point then adds a `line_to`; a click with no motion gives a zero-length line, which the round line cap draws as a dot. Returning `FALSE` lets GTK continue its own drawing.

### main
```nasm
    ccall gtk_drawing_area_new
    mov [area], rax
    mov r14, rax
    ccall gtk_widget_add_events, r14, GDK_BUTTON_PRESS_MASK | GDK_BUTTON1_MOTION_MASK | GDK_SCROLL_MASK
    g_signal_connect r14, sig_draw, on_draw, 0
    g_signal_connect r14, sig_press, on_press, 0
    g_signal_connect r14, sig_motion, on_motion, 0
    g_signal_connect r14, sig_scroll, on_scroll, 0
    ccall gtk_box_pack_start, r13, r14, TRUE, TRUE, 0
```
A drawing area receives no mouse events until it asks for them with `gtk_widget_add_events`. The masks combine with `|` at assembly time. The rest of `main` is the pattern from [[Example - gtk_hello]]: window, vertical box, drawing area (expanding) and a Clear button whose handler sets `npoints` to 0 and queues a redraw.

## Things to try

1. Add a keyboard shortcut: connect `"key-press-event"` on the window and clear the canvas on a key. The key value is a dword at offset 28 of `GdkEventKey` (`keyval`).
2. Show the current colour and brush size in the window title with `g_snprintf` and `gtk_window_set_title`.
3. Draw straight lines instead of freehand: on motion, overwrite the last point of the stroke instead of appending.
4. Save the picture: create an image surface with `cairo_image_surface_create`, a context with `cairo_create`, call `on_draw` with it, then `cairo_surface_write_to_png`. All four functions are declared in [[gtk.inc]]; [[Recipe - Drawing with Cairo]] shows this.
5. Make the array grow instead of having a fixed size: see [[Recipe - Allocate Memory]].

## See also
- [[Recipe - Drawing with Cairo]]
- [[ccallf]]
- [[Cairo Constants]]
- [[Example - gtk_hello]]
- [[Debugging with edb and gdb]]: calling a callback by hand, as the test does
