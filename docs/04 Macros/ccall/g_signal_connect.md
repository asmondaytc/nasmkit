---
tags: [macro, layer/gtk]
layer: "[[gtk.inc]]"
---
# g_signal_connect

Connect a handler function to a GTK signal: "when the button is clicked, call `on_click`". In C, `g_signal_connect` is a macro over `g_signal_connect_data`; `gtk.inc` provides the same macro for NASM.

## Syntax
```nasm
g_signal_connect INSTANCE, SIGNAL, HANDLER, DATA
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `INSTANCE` | the widget (or other GObject) that emits the signal | register, `qword [mem]` |
| `SIGNAL` | the signal name as a NUL-terminated string | label defined with [[cstr]]: `cstr sig_clicked, "clicked"` |
| `HANDLER` | the function to call | label of a [[cfunc]], or a C function such as `gtk_main_quit` |
| `DATA` | a pointer handed to the handler as its last argument | register, immediate (`NULL`), label, `qword [mem]` |

## Result
`rax` = the handler ID (a positive number), which `g_signal_handler_disconnect` accepts if you ever want to remove the handler. 0 means the connection failed; GTK also prints a warning such as `signal 'clicked' is invalid for instance ...`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm15, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
One handler for each of the common signals. It builds with `tools/nkbuild`; run it on a desktop to try it.
```nasm
; sig_ex.asm - one handler for each common GTK signal
%include "gtk.inc"

cstr sig_destroy, "destroy"
cstr sig_clicked, "clicked"
cstr sig_draw,    "draw"
cstr sig_press,   "button-press-event"
cstr sig_motion,  "motion-notify-event"
cstr sig_scroll,  "scroll-event"
cstr reset_text,  "Reset"
cstr fmt_press,   "button %u at %.0f, %.0f", 10

%define gdk_scroll_direction 44         ; GdkEventScroll: dword, 0 up, 1 down

section .data
mouse_x: dq 0.0
mouse_y: dq 0.0
radius:  dq 20.0

section .bss
area: resq 1

section .text
global main

; void on_reset(GtkButton *button, gpointer data)
cfunc on_reset
    mov rax, __?float64?__(20.0)
    mov [radius], rax
    ccall gtk_widget_queue_draw, qword [area]
cret

; gboolean on_draw(GtkWidget *widget, cairo_t *cr, gpointer data)
cfunc on_draw
    mov r12, rsi                            ; r12 = cairo context
    ccallf cairo_set_source_rgb, {r12}, {1.0, 1.0, 1.0}
    ccall cairo_paint, r12
    ccallf cairo_set_source_rgb, {r12}, {0.2, 0.4, 0.9}
    ccallf cairo_arc, {r12}, {qword [mouse_x], qword [mouse_y], qword [radius], 0.0, M_TWO_PI}
    ccall cairo_fill, r12
    mov eax, FALSE                          ; let other handlers draw too
cret

; gboolean on_press(GtkWidget *widget, GdkEventButton *event, gpointer data)
cfunc on_press
    mov eax, [rsi + gdk_ev_button]          ; dword: 1 left, 2 middle, 3 right
    movsd xmm0, [rsi + gdk_ev_x]            ; doubles
    movsd xmm1, [rsi + gdk_ev_y]
    ccallf g_print, {fmt_press, rax}, {xmm0, xmm1}
    mov eax, TRUE                           ; handled: stop here
cret

; gboolean on_motion(GtkWidget *widget, GdkEventMotion *event, gpointer data)
cfunc on_motion
    mov r12, rdi
    mov rax, [rsi + gdk_ev_x]               ; copy the doubles bit for bit
    mov [mouse_x], rax
    mov rax, [rsi + gdk_ev_y]
    mov [mouse_y], rax
    ccall gtk_widget_queue_draw, r12
    mov eax, TRUE
cret

; gboolean on_scroll(GtkWidget *widget, GdkEventScroll *event, gpointer data)
cfunc on_scroll
    mov r12, rdi
    movsd xmm0, [radius]
    mov rax, __?float64?__(2.0)
    movq xmm1, rax
    cmp dword [rsi + gdk_scroll_direction], 0
    jne .down
    addsd xmm0, xmm1                        ; wheel up: bigger
    jmp .store
.down:
    subsd xmm0, xmm1                        ; wheel down: smaller
.store:
    movsd [radius], xmm0
    ccall gtk_widget_queue_draw, r12
    mov eax, TRUE
cret

cfunc main
    ccall gtk_init, 0, 0
    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax                            ; r12 = window
    ccall gtk_window_set_default_size, r12, 400, 300
    g_signal_connect r12, sig_destroy, gtk_main_quit, NULL

    ccall gtk_box_new, GTK_ORIENTATION_VERTICAL, 4
    mov r13, rax                            ; r13 = box
    ccall gtk_container_add, r12, r13

    ccall gtk_drawing_area_new
    mov [area], rax
    mov r14, rax                            ; r14 = drawing area
    ccall gtk_widget_add_events, r14, GDK_BUTTON_PRESS_MASK | GDK_POINTER_MOTION_MASK | GDK_SCROLL_MASK
    g_signal_connect r14, sig_draw,   on_draw,   NULL
    g_signal_connect r14, sig_press,  on_press,  NULL
    g_signal_connect r14, sig_motion, on_motion, NULL
    g_signal_connect r14, sig_scroll, on_scroll, NULL
    ccall gtk_box_pack_start, r13, r14, TRUE, TRUE, 0

    ccall gtk_button_new_with_label, reset_text
    mov r15, rax
    g_signal_connect r15, sig_clicked, on_reset, NULL
    ccall gtk_box_pack_start, r13, r15, FALSE, FALSE, 0

    ccall gtk_widget_show_all, r12
    ccall gtk_main
    xor eax, eax
cret
```
Clicking in the drawing area prints a line like `button 1 at 212, 87` on the terminal.

## Handler signatures
The handler's arguments arrive in `rdi`, `rsi`, `rdx`, … as for any C function. The last argument is always your `DATA`.

| Signal | Emitted by | Handler (C prototype) | Registers on entry | Return |
|---|---|---|---|---|
| `clicked` | `GtkButton`, `GtkCheckButton` | `void h(GtkButton *b, gpointer data)` | rdi = button, rsi = data | nothing |
| `destroy` | any widget, usually the window | `void h(GtkWidget *w, gpointer data)` | rdi = widget, rsi = data | nothing |
| `draw` | any widget, usually `GtkDrawingArea` | `gboolean h(GtkWidget *w, cairo_t *cr, gpointer data)` | rdi = widget, rsi = `cairo_t*`, rdx = data | `FALSE` to let drawing continue, `TRUE` to stop |
| `button-press-event` | any widget with `GDK_BUTTON_PRESS_MASK` | `gboolean h(GtkWidget *w, GdkEventButton *ev, gpointer data)` | rdi = widget, rsi = event, rdx = data | `TRUE` = handled |
| `button-release-event` | needs `GDK_BUTTON_RELEASE_MASK` | same as press | same | `TRUE` = handled |
| `motion-notify-event` | needs `GDK_POINTER_MOTION_MASK`, `GDK_BUTTON_MOTION_MASK` or `GDK_BUTTON1_MOTION_MASK` | `gboolean h(GtkWidget *w, GdkEventMotion *ev, gpointer data)` | rdi = widget, rsi = event, rdx = data | `TRUE` = handled |
| `scroll-event` | needs `GDK_SCROLL_MASK` | `gboolean h(GtkWidget *w, GdkEventScroll *ev, gpointer data)` | rdi = widget, rsi = event, rdx = data | `TRUE` = handled |
| `key-press-event` | the window, or a focused widget with `GDK_KEY_PRESS_MASK` | `gboolean h(GtkWidget *w, GdkEventKey *ev, gpointer data)` | rdi = widget, rsi = event, rdx = data | `TRUE` = handled |

Reading the event structures (offsets checked against the GTK 3 headers on x86-64):

| Field | Offset | Size | `gtk.inc` name | Valid in |
|---|---|---|---|---|
| event type | 0 | dword | `gdk_ev_type` | all events |
| x (widget coordinates) | 24 | double | `gdk_ev_x` | button, motion, scroll |
| y | 32 | double | `gdk_ev_y` | button, motion, scroll |
| modifier/button state | 48 | dword | `gdk_ev_state` | button, motion (**not** scroll or key) |
| button number | 52 | dword | `gdk_ev_button` | button press/release |
| scroll state | 40 | dword | (none) | scroll |
| scroll direction: 0 up, 1 down, 2 left, 3 right, 4 smooth | 44 | dword | (none) | scroll |
| key state | 24 | dword | (none) | key |
| key value (`GDK_KEY_*`) | 28 | dword | (none) | key |

Define the missing ones yourself, as the example does: `%define gdk_scroll_direction 44`. See [[GTK and GDK Constants]].

## Notes
- **Handlers must be safe C callbacks.** GTK calls them from its main loop, which keeps its own data in rbx, rbp and r12–r15. Write every handler with [[cfunc]] and [[cret]]. Inside, use [[ccall]] for every C call (it aligns the stack).
- **Event handlers must return a value.** A `gboolean` handler that leaves garbage in `eax` sometimes "handles" the event and sometimes not. Always end with `mov eax, TRUE` or `mov eax, FALSE`.
- **Mouse events need event masks.** A `GtkDrawingArea` receives no `button-press-event`, `motion-notify-event` or `scroll-event` until you call `gtk_widget_add_events` with the matching `GDK_*_MASK`, before the widget is shown.
- **The signal name is a C string.** Pass a [[cstr]] label. A typo is not an assembly error: GTK prints a warning at run time and `rax` is 0.
- **`gtk_main_quit` as a handler.** Connecting `destroy` on the main window to `gtk_main_quit` ends `gtk_main` when the window closes. Without it the program keeps running after the window is gone.
- **`DATA`** is any 64-bit value: a pointer to your own state, a widget to update, or `NULL`. It lets one handler serve several widgets.
- The coordinates in mouse events are doubles. Copy them as raw 8-byte values (`mov rax, [rsi + gdk_ev_x]`) or load them with `movsd`, and convert with `cvttsd2si` for integer pixels.

## Under the hood
```nasm
    ; g_signal_connect r14, sig_draw, on_draw, NULL  expands to:
    ccall g_signal_connect_data, r14, sig_draw, on_draw, NULL, 0, 0
    ; g_signal_connect_data(instance, signal, handler, data,
    ;                       destroy_data = NULL, connect_flags = 0)
```

## See also
- [[gtk.inc]]: the declared GTK and Cairo functions
- [[cfunc]], [[cret]]: write the handlers
- [[ccall]], [[ccallf]]
- [[GTK and GDK Constants]], [[Cairo Constants]]
- [[Recipe - GTK Application]]
- [[Recipe - Drawing with Cairo]]
- [[Example - gtk_hello]], [[Example - paint]]
