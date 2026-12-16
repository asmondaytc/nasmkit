---
tags: [recipe, layer/gtk, cairo]
---
# Recipe - Drawing with Cairo

**Goal:** draw shapes, lines and text in a GTK window with Cairo, and react to mouse clicks. Then the same drawing code without a window, saved as a PNG.

Cairo takes coordinates, sizes, angles and colours as `double`s. Doubles are passed in `xmm` registers, so every Cairo call with numbers goes through [[ccallf]] `FUNC, {integer and pointer args}, {double args}`. See [[Doubles and SSE Registers]].

## The program

A window with a filled rectangle, a circle outline, a line across the window, bold text, and an orange dot wherever you click.

```nasm
; shapes.asm - Cairo drawing in a GTK window; click to drop dots
%include "gtk.inc"

%define CAIRO_FONT_SLANT_NORMAL 0       ; not in gtk.inc: from cairo.h
%define CAIRO_FONT_WEIGHT_BOLD  1
%define MAX_DOTS 100

section .rodata
cstr win_title,   "Cairo shapes - click to add dots"
cstr sig_destroy, "destroy"
cstr sig_draw,    "draw"
cstr sig_press,   "button-press-event"
cstr font_name,   "Sans"
cstr hello_text,  "Hello from NASM"

section .bss
dots:   resq 2 * MAX_DOTS       ; x, y doubles for each click
ndots:  resq 1

section .text
global main

; gboolean on_draw(GtkWidget *w, cairo_t *cr, gpointer data)
cfunc on_draw
    mov r12, rsi                            ; r12 = cairo_t*
    ccall gtk_widget_get_allocated_width, rdi
    mov r13, rax                            ; r13 = width (int)

    ; background
    ccallf cairo_set_source_rgb, {r12}, {0.95, 0.95, 0.90}
    ccall cairo_paint, r12

    ; filled rectangle
    ccallf cairo_set_source_rgb, {r12}, {0.20, 0.40, 0.80}
    ccallf cairo_rectangle, {r12}, {20.0, 20.0, 120.0, 80.0}
    ccall cairo_fill, r12

    ; circle outline: arc(x, y, radius, start angle, end angle)
    ccallf cairo_set_source_rgb, {r12}, {0.80, 0.20, 0.20}
    ccallf cairo_set_line_width, {r12}, {4.0}
    ccallf cairo_arc, {r12}, {220.0, 60.0, 40.0, 0.0, M_TWO_PI}
    ccall cairo_stroke, r12

    ; diagonal line across the whole width
    ccallf cairo_set_source_rgb, {r12}, {0.10, 0.60, 0.30}
    ccallf cairo_set_line_width, {r12}, {2.0}
    ccallf cairo_move_to, {r12}, {0.0, 120.0}
    cvtsi2sd xmm0, r13                      ; width as a double
    ccallf cairo_line_to, {r12}, {xmm0, 140.0}
    ccall cairo_stroke, r12

    ; text: font, size, position of the baseline start, then the string
    ccallf cairo_set_source_rgb, {r12}, {0.0, 0.0, 0.0}
    ccall cairo_select_font_face, r12, font_name, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_BOLD
    ccallf cairo_set_font_size, {r12}, {22.0}
    ccallf cairo_move_to, {r12}, {20.0, 180.0}
    ccall cairo_show_text, r12, hello_text

    ; one dot per click
    ccallf cairo_set_source_rgba, {r12}, {0.9, 0.5, 0.0, 0.8}
    lea rbx, [dots]
    mov r14, [ndots]
.dot:
    test r14, r14
    jz .done
    ccallf cairo_arc, {r12}, {qword [rbx], qword [rbx + 8], 8.0, 0.0, M_TWO_PI}
    ccall cairo_fill, r12
    add rbx, 16
    dec r14
    jmp .dot
.done:
    mov eax, FALSE                          ; let GTK continue
cret

; gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer data)
cfunc on_press
    mov r12, rdi
    mov rax, [ndots]
    cmp rax, MAX_DOTS
    jae .done
    shl rax, 4                              ; 16 bytes per dot
    lea rcx, [dots]
    add rcx, rax
    mov rdx, [rsi + gdk_ev_x]               ; doubles copied bit for bit
    mov [rcx], rdx
    mov rdx, [rsi + gdk_ev_y]
    mov [rcx + 8], rdx
    inc qword [ndots]
    ccall gtk_widget_queue_draw, r12        ; ask for a redraw
.done:
    mov eax, TRUE                           ; handled
cret

cfunc main
    ccall gtk_init, 0, 0
    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax
    ccall gtk_window_set_title, r12, win_title
    ccall gtk_window_set_default_size, r12, 400, 220
    g_signal_connect r12, sig_destroy, gtk_main_quit, 0

    ccall gtk_drawing_area_new
    mov r13, rax
    ccall gtk_widget_add_events, r13, GDK_BUTTON_PRESS_MASK
    g_signal_connect r13, sig_draw, on_draw, 0
    g_signal_connect r13, sig_press, on_press, 0
    ccall gtk_container_add, r12, r13

    ccall gtk_widget_show_all, r12
    ccall gtk_main
    xor eax, eax
cret
```

```sh
tools/nkbuild shapes.asm && build/shapes
```

To check the drawing without showing a window, the handlers were called from gdb with two fake clicks, rendering into an image instead of the screen (the same method as the test of [[Example - paint]]). The drawing area was never placed in a window, so its width is 1 and the green line ends at the left edge:

```sh
cat > shapes.gdb <<'GDB'
break gtk_widget_show_all
run
set $w = (void*)gtk_drawing_area_new()
set $ev = (char*)calloc(1, 128)
set *(int*)($ev+52) = 1
set *(double*)($ev+24) = 300.0
set *(double*)($ev+32) = 170.0
call (int)on_press($w, $ev, 0)
set *(double*)($ev+24) = 340.0
call (int)on_press($w, $ev, 0)
print *(long*)&ndots
set $s = (void*)cairo_image_surface_create(0, 400, 220)
set $cr = (void*)cairo_create($s)
call (int)on_draw($w, $cr, 0)
call (int)cairo_surface_write_to_png($s, "shapes.png")
kill
GDB
gdb -q -batch -x shapes.gdb build/shapes
```
```text
$1 = 1
$2 = 1
$3 = 2
$4 = 0
$5 = 0
```

`$1` and `$2` are the `TRUE` returned by the two clicks, `$3` the number of dots stored, `$4` the `FALSE` from `on_draw` and `$5` the Cairo status of the PNG write (0 = success).

The resulting `shapes.png` (400 x 220): a pale background, a blue filled rectangle at the top left, a red circle outline to its right, "Hello from NASM" in bold black below them, and two orange dots at (300, 170) and (340, 170).

## Step by step

### 1. A drawing area and its signals
`gtk_drawing_area_new` makes an empty widget to draw on. Connect:
- `"draw"`: GTK calls `gboolean on_draw(GtkWidget *w, cairo_t *cr, gpointer data)` whenever the area must be painted (shown, resized, uncovered, or after `gtk_widget_queue_draw`).
- `"button-press-event"`: `gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer data)`.

A drawing area gets no mouse events unless it asks: `gtk_widget_add_events(area, GDK_BUTTON_PRESS_MASK)`. Add `GDK_BUTTON1_MOTION_MASK` for dragging and `GDK_SCROLL_MASK` for the wheel ([[GTK and GDK Constants]]).

### 2. The draw handler
The `cairo_t*` arrives in `rsi`; keep it in `r12` ([[cfunc]] saved it). Draw from back to front:
- **Colour:** `ccallf cairo_set_source_rgb, {r12}, {r, g, b}` with components from 0.0 to 1.0; `cairo_set_source_rgba` adds alpha (0.0 transparent to 1.0 opaque).
- **Background:** `cairo_paint` fills everything with the current colour.
- **Paths, then fill or stroke:** `cairo_rectangle(x, y, width, height)`, `cairo_arc(xc, yc, radius, angle1, angle2)` (radians; `M_TWO_PI` from [[gtk.inc]] is a full circle), `cairo_move_to` / `cairo_line_to`. A path is invisible until `cairo_fill` (paint its inside) or `cairo_stroke` (paint its outline, `cairo_set_line_width` wide). Both clear the path; the `_preserve` versions keep it, to fill and stroke the same shape.
- **Text:** `cairo_select_font_face(cr, family, slant, weight)` (two integer constants defined at the top of the program; they are not in `gtk.inc`), `cairo_set_font_size`, `cairo_move_to` the *baseline* start, then `cairo_show_text(cr, string)` with a NUL-terminated string.
- **Return** `FALSE` in `eax`.

Coordinates are in pixels from the top-left corner of the area, `y` growing downwards.

### 3. Doubles from registers and memory
- A constant: `{20.0, 180.0}`. It needs a decimal point: `20` alone is an integer, and NASM stops with `error: expecting floating-point number`.
- An integer in a register: convert first. `cvtsi2sd xmm0, r13`, then pass `xmm0`. That is how the width from `gtk_widget_get_allocated_width` becomes the end of the line.
- A double in memory: `qword [rbx]`, as for the stored dots.

[[ccallf]] puts the doubles in `xmm0`, `xmm1`, ... in order, and the integer arguments in `rdi`, `rsi`, ... as usual.

### 4. Mouse input
`GdkEventButton` holds the pointer position as doubles: `gdk_ev_x` (offset 24) and `gdk_ev_y` (offset 32), and the button number as a dword at `gdk_ev_button` (52). A double is 8 bytes, so `mov rdx, [rsi + gdk_ev_x]` / `mov [rcx], rdx` copies it unchanged. After storing, `gtk_widget_queue_draw(widget)` asks for a redraw; the handler returns `TRUE` to say the event was handled.

## Without a window: draw to a PNG

The same Cairo calls work on an image surface, with no display needed. Useful for generating images, and for testing drawing code.

```nasm
; topng.asm - draw with Cairo into an image and save it as PNG (no window)
%include "gtk.inc"

section .rodata
cstr out_name, "out.png"

section .text
global main
cfunc main
    ccall cairo_image_surface_create, CAIRO_FORMAT_ARGB32, 200, 100
    mov r12, rax                            ; r12 = surface
    ccall cairo_create, r12
    mov r13, rax                            ; r13 = cairo_t*

    ccallf cairo_set_source_rgb, {r13}, {1.0, 1.0, 1.0}
    ccall cairo_paint, r13
    ccallf cairo_set_source_rgb, {r13}, {0.2, 0.4, 0.8}
    ccallf cairo_arc, {r13}, {100.0, 50.0, 40.0, 0.0, M_TWO_PI}
    ccall cairo_fill, r13

    ccall cairo_surface_write_to_png, r12, out_name   ; eax = 0 on success
    mov ebx, eax
    ccall cairo_destroy, r13
    ccall cairo_surface_destroy, r12
    mov eax, ebx                            ; exit status: cairo status
cret
```
```text
$ build/topng; echo "exit=$?"
exit=0
$ file out.png
out.png: PNG image data, 200 x 100, 8-bit/color RGB, non-interlaced
```

`cairo_image_surface_create(format, width, height)` makes an in-memory image, `cairo_create` a context for it, and `cairo_surface_write_to_png` saves it and returns a Cairo status (0 = success). Free both with `cairo_destroy` and `cairo_surface_destroy`. The program still includes `gtk.inc` because that is where the Cairo functions are declared, so it links with GTK, but it never calls `gtk_init`.

## Variations

- **Line style:** `cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)`, `cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND)` ([[Cairo Constants]]).
- **Relative lines:** `cairo_rel_line_to(cr, dx, dy)`; close a shape with `cairo_close_path`.
- **Transformations:** wrap a block in `cairo_save` / `cairo_restore`, and inside it `cairo_translate(cr, x, y)`, `cairo_rotate(cr, radians)`, `cairo_scale(cr, sx, sy)`. Draw a shape around (0, 0) and move it into place.
- **Dragging:** add `GDK_BUTTON1_MOTION_MASK` and connect `"motion-notify-event"`; the event has the same `x`/`y` offsets. [[Example - paint]].
- **Size of the area:** `gtk_widget_get_allocated_width` / `_height` in the draw handler (an `int` in `eax`).
- **Animation:** `ccall g_timeout_add, 16, on_tick, area` and call `gtk_widget_queue_draw` in `on_tick`; return `TRUE` to keep the timer.
- **Text extents, gradients, images:** Cairo has many more functions; declare them with `extern` in your program ([[Recipe - Call Any C Function]]).

## See also
- [[Example - paint]]
- [[ccallf]], [[Doubles and SSE Registers]]
- [[Cairo Constants]], [[GTK and GDK Constants]]
- [[Recipe - GTK Application]]
- [[gtk.inc]]
