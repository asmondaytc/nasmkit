---
tags: [layer]
file: include/gtk.inc
---
# gtk.inc

Graphical desktop programs with GTK 3, and 2D drawing with Cairo. The file declares the most useful GTK, GLib and Cairo functions, defines the constants they need (window types, orientations, GDK event masks, Cairo line caps, `M_PI`), the field offsets of GDK mouse events, and one macro: [[g_signal_connect]]. Every function is called with [[ccall]], or [[ccallf]] when it takes `double` arguments (all Cairo coordinates and colors).

```nasm
%include "gtk.inc"
global main
```

## When to use it
- Windows with buttons, labels, text entries, dialogs.
- Drawing with the mouse or showing graphics: a `GtkDrawingArea` plus its `draw` signal gives you a Cairo context.
- Off-screen image generation with Cairo (`cairo_image_surface_create` + `cairo_surface_write_to_png`), which needs no window at all.
- For games and per-pixel animation at a fixed frame rate, [[sdl2.inc]] is the better fit.

## What it includes
- [[ccall.inc]] (and through it [[syscalls.inc]]): `ccall`, `ccallf`, `cfunc`, `cret`, `TRUE`, `FALSE`, `NULL`.

## Linking
- The program must define **`global main`**, written with [[cfunc]].
- `nkbuild` sees `%include "gtk.inc"` and adds `pkg-config --libs gtk+-3.0` (GTK, GDK, Cairo, Pango, GLib, GObject). See [[Building with nkbuild#Linking rules]].

## How a GTK program runs
1. `ccall gtk_init, 0, 0` (`argc`/`argv` may be NULL).
2. Create widgets; each `gtk_*_new` returns a pointer in `rax`. Keep them in r12–r15 or in `.bss` variables.
3. Connect handlers with [[g_signal_connect]]. Handlers are [[cfunc]]s.
4. `ccall gtk_widget_show_all, window`, then `ccall gtk_main`. GTK now calls your handlers; `gtk_main` returns after `gtk_main_quit`.

GTK prints warnings (`Gtk-CRITICAL ... assertion 'GTK_IS_WIDGET (widget)' failed`) when it gets a bad pointer. Read them: they name the function that received the wrong argument.

## Macros
| Macro | What it does |
|---|---|
| [[g_signal_connect]] | connect a handler to a signal: `g_signal_connect INSTANCE, SIGNAL, HANDLER, DATA` |

## Declared functions

### Main loop and GLib
| Function | C prototype | What it does |
|---|---|---|
| `gtk_init` | `void gtk_init(int *argc, char ***argv)` | initialise GTK: `ccall gtk_init, 0, 0` |
| `gtk_main` | `void gtk_main(void)` | run the event loop until `gtk_main_quit` |
| `gtk_main_quit` | `void gtk_main_quit(void)` | make `gtk_main` return; often a `destroy` handler |
| `g_signal_connect_data` | `gulong g_signal_connect_data(gpointer inst, const char *sig, GCallback h, gpointer data, GClosureNotify destroy, int flags)` | used by [[g_signal_connect]] |
| `g_timeout_add` | `guint g_timeout_add(guint ms, GSourceFunc f, gpointer data)` | call `gboolean f(gpointer data)` every `ms` ms while it returns `TRUE` |
| `g_idle_add` | `guint g_idle_add(GSourceFunc f, gpointer data)` | call `f` whenever the loop is idle, while it returns `TRUE` |
| `g_snprintf` | `int g_snprintf(char *buf, gulong n, const char *fmt, ...)` | `snprintf` (variadic: `ccall`, or `ccallf` for `%f`) |
| `g_print` | `void g_print(const char *fmt, ...)` | `printf` to stdout |
| `g_free` | `void g_free(gpointer p)` | free memory GLib allocated for you |

### Widgets in general
| Function | C prototype | What it does |
|---|---|---|
| `gtk_widget_show` | `void gtk_widget_show(GtkWidget *w)` | make one widget visible |
| `gtk_widget_show_all` | `void gtk_widget_show_all(GtkWidget *w)` | show a widget and everything inside it |
| `gtk_widget_hide` | `void gtk_widget_hide(GtkWidget *w)` | hide it |
| `gtk_widget_destroy` | `void gtk_widget_destroy(GtkWidget *w)` | destroy it (and its children) |
| `gtk_widget_set_sensitive` | `void gtk_widget_set_sensitive(GtkWidget *w, gboolean on)` | enable or grey out |
| `gtk_widget_set_size_request` | `void gtk_widget_set_size_request(GtkWidget *w, int width, int height)` | minimum size in pixels (-1 = natural) |
| `gtk_widget_queue_draw` | `void gtk_widget_queue_draw(GtkWidget *w)` | ask for a redraw: the `draw` signal follows |
| `gtk_widget_grab_focus` | `void gtk_widget_grab_focus(GtkWidget *w)` | give it keyboard focus |
| `gtk_widget_add_events` | `void gtk_widget_add_events(GtkWidget *w, int mask)` | receive more events: `GDK_*_MASK` ORed together |
| `gtk_widget_get_allocated_width` | `int gtk_widget_get_allocated_width(GtkWidget *w)` | current width in pixels (`eax`) |
| `gtk_widget_get_allocated_height` | `int gtk_widget_get_allocated_height(GtkWidget *w)` | current height (`eax`) |

### Windows and dialogs
| Function | C prototype | What it does |
|---|---|---|
| `gtk_window_new` | `GtkWidget *gtk_window_new(GtkWindowType type)` | new window: `GTK_WINDOW_TOPLEVEL` |
| `gtk_window_set_title` | `void gtk_window_set_title(GtkWindow *w, const char *title)` | title bar text |
| `gtk_window_set_default_size` | `void gtk_window_set_default_size(GtkWindow *w, int width, int height)` | starting size |
| `gtk_window_set_position` | `void gtk_window_set_position(GtkWindow *w, GtkWindowPosition pos)` | e.g. `GTK_WIN_POS_CENTER` |
| `gtk_window_set_resizable` | `void gtk_window_set_resizable(GtkWindow *w, gboolean on)` | allow resizing |
| `gtk_message_dialog_new` | `GtkWidget *gtk_message_dialog_new(GtkWindow *parent, int flags, int type, int buttons, const char *fmt, ...)` | message box; type 0 info, 1 warning, 2 question, 3 error; buttons 1 = OK |
| `gtk_dialog_run` | `int gtk_dialog_run(GtkDialog *d)` | show a dialog modally; `eax` = response; destroy it afterwards |
| `gtk_message_dialog_format_secondary_text` | `void …(GtkMessageDialog *d, const char *fmt, ...)` | a second, smaller line of text |
| `gtk_file_chooser_native_new` | `GtkFileChooserNative *…(const char *title, GtkWindow *parent, int action, const char *accept_label, const char *cancel_label)` | the desktop's Open / Save dialog; `GTK_FILE_CHOOSER_ACTION_OPEN` or `_SAVE` |
| `gtk_native_dialog_run` | `int gtk_native_dialog_run(GtkNativeDialog *d)` | run it; `eax` = `GTK_RESPONSE_ACCEPT` if a file was chosen |
| `gtk_file_chooser_get_filename` | `char *…(GtkFileChooser *c)` | the chosen file name; free it with `g_free` |
| `gtk_file_chooser_set_do_overwrite_confirmation` | `void …(GtkFileChooser *c, gboolean on)` | Save dialog asks before replacing a file |
| `g_object_unref` | `void g_object_unref(gpointer obj)` | release an object you created (the native file dialog) |

### Text editing
| Function | C prototype | What it does |
|---|---|---|
| `gtk_text_buffer_get_bounds` | `void …(GtkTextBuffer *b, GtkTextIter *start, GtkTextIter *end)` | fill two iterators (reserve `GTK_TEXT_ITER_SIZE` bytes each) with the start and end |
| `gtk_text_buffer_get_text` | `char *…(GtkTextBuffer *b, GtkTextIter *s, GtkTextIter *e, gboolean hidden)` | the text between them, UTF-8, NUL-terminated; `g_free` it |
| `gtk_text_buffer_get_modified` / `set_modified` | `gboolean …(GtkTextBuffer *b)` / `void …(b, gboolean)` | the "unsaved changes" flag; its change emits `modified-changed` |
| `gtk_text_buffer_get_char_count` | `int …(GtkTextBuffer *b)` | characters in the buffer |
| `gtk_text_view_set_monospace` | `void …(GtkTextView *v, gboolean on)` | fixed-width font |
| `gtk_text_view_set_wrap_mode` | `void …(GtkTextView *v, int mode)` | `GTK_WRAP_NONE` / `GTK_WRAP_WORD` |
| `gtk_text_view_set_left_margin` / `right_margin` | `void …(GtkTextView *v, int pixels)` | space beside the text |
| `gtk_widget_set_vexpand` / `set_hexpand` | `void …(GtkWidget *w, gboolean on)` | let the widget take extra space |

`apps/notes` is a complete editor built from these; see [[Application - notes]].

### Containers and layout
| Function | C prototype | What it does |
|---|---|---|
| `gtk_container_add` | `void gtk_container_add(GtkContainer *c, GtkWidget *child)` | put a child in a window, button or other single-child container |
| `gtk_container_set_border_width` | `void gtk_container_set_border_width(GtkContainer *c, guint px)` | empty margin |
| `gtk_box_new` | `GtkWidget *gtk_box_new(GtkOrientation o, int spacing)` | a row or column: `GTK_ORIENTATION_VERTICAL`, gap in pixels |
| `gtk_box_pack_start` | `void gtk_box_pack_start(GtkBox *b, GtkWidget *child, gboolean expand, gboolean fill, guint padding)` | add at the top/left |
| `gtk_box_pack_end` | same arguments | add at the bottom/right |
| `gtk_box_set_spacing` | `void gtk_box_set_spacing(GtkBox *b, int spacing)` | change the gap |
| `gtk_grid_new` | `GtkWidget *gtk_grid_new(void)` | a table layout |
| `gtk_grid_attach` | `void gtk_grid_attach(GtkGrid *g, GtkWidget *child, int left, int top, int width, int height)` | place a child in cells (6 arguments: the most `ccall` takes) |
| `gtk_grid_set_row_spacing` | `void gtk_grid_set_row_spacing(GtkGrid *g, guint px)` | gap between rows |
| `gtk_grid_set_column_spacing` | `void gtk_grid_set_column_spacing(GtkGrid *g, guint px)` | gap between columns |
| `gtk_scrolled_window_new` | `GtkWidget *gtk_scrolled_window_new(GtkAdjustment *h, GtkAdjustment *v)` | scrollable container: `ccall gtk_scrolled_window_new, NULL, NULL` |

### Common widgets
| Function | C prototype | What it does |
|---|---|---|
| `gtk_label_new` | `GtkWidget *gtk_label_new(const char *text)` | a text label |
| `gtk_label_set_text` | `void gtk_label_set_text(GtkLabel *l, const char *text)` | change its text |
| `gtk_label_set_markup` | `void gtk_label_set_markup(GtkLabel *l, const char *markup)` | text with Pango markup: `<b>bold</b>` |
| `gtk_button_new_with_label` | `GtkWidget *gtk_button_new_with_label(const char *text)` | a push button; signal `clicked` |
| `gtk_button_set_label` | `void gtk_button_set_label(GtkButton *b, const char *text)` | change its text |
| `gtk_entry_new` | `GtkWidget *gtk_entry_new(void)` | one-line text input; signal `activate` on Enter |
| `gtk_entry_get_text` | `const char *gtk_entry_get_text(GtkEntry *e)` | current text (owned by GTK: do not free) |
| `gtk_entry_set_text` | `void gtk_entry_set_text(GtkEntry *e, const char *text)` | set the text |
| `gtk_check_button_new_with_label` | `GtkWidget *gtk_check_button_new_with_label(const char *text)` | check box; signal `toggled` |
| `gtk_toggle_button_get_active` | `gboolean gtk_toggle_button_get_active(GtkToggleButton *b)` | `eax` = 1 if checked |
| `gtk_text_view_new` | `GtkWidget *gtk_text_view_new(void)` | multi-line text area |
| `gtk_text_view_get_buffer` | `GtkTextBuffer *gtk_text_view_get_buffer(GtkTextView *v)` | its text buffer |
| `gtk_text_buffer_set_text` | `void gtk_text_buffer_set_text(GtkTextBuffer *b, const char *text, int len)` | replace the text; `len` = -1 for NUL-terminated |
| `gtk_drawing_area_new` | `GtkWidget *gtk_drawing_area_new(void)` | a blank canvas; draw in its `draw` handler |

### Cairo
Cairo coordinates, sizes, angles and color channels are `double`s: call these with [[ccallf]]. Colors run from 0.0 to 1.0; angles are in radians, measured clockwise from the positive x axis (y grows downwards).

| Function | C prototype | Call as |
|---|---|---|
| `cairo_set_source_rgb` | `void (cairo_t *cr, double r, double g, double b)` | `ccallf cairo_set_source_rgb, {cr}, {r, g, b}` |
| `cairo_set_source_rgba` | `void (cairo_t *cr, double r, double g, double b, double a)` | `ccallf …, {cr}, {r, g, b, a}` |
| `cairo_paint` | `void (cairo_t *cr)` | `ccall cairo_paint, cr`: fill everything with the source |
| `cairo_move_to` | `void (cairo_t *cr, double x, double y)` | `ccallf …, {cr}, {x, y}` |
| `cairo_line_to` | `void (cairo_t *cr, double x, double y)` | `ccallf …, {cr}, {x, y}` |
| `cairo_rel_line_to` | `void (cairo_t *cr, double dx, double dy)` | `ccallf …, {cr}, {dx, dy}` |
| `cairo_close_path` | `void (cairo_t *cr)` | `ccall` |
| `cairo_rectangle` | `void (cairo_t *cr, double x, double y, double w, double h)` | `ccallf …, {cr}, {x, y, w, h}` |
| `cairo_arc` | `void (cairo_t *cr, double xc, double yc, double r, double a1, double a2)` | `ccallf …, {cr}, {xc, yc, r, 0.0, M_TWO_PI}` for a circle |
| `cairo_new_path` | `void (cairo_t *cr)` | `ccall`: discard the current path |
| `cairo_stroke` | `void (cairo_t *cr)` | `ccall`: draw the path's outline, then clear it |
| `cairo_fill` | `void (cairo_t *cr)` | `ccall`: fill the path, then clear it |
| `cairo_stroke_preserve` | `void (cairo_t *cr)` | `ccall`: stroke and keep the path |
| `cairo_fill_preserve` | `void (cairo_t *cr)` | `ccall`: fill and keep the path |
| `cairo_set_line_width` | `void (cairo_t *cr, double w)` | `ccallf …, {cr}, {w}` |
| `cairo_set_line_cap` | `void (cairo_t *cr, int cap)` | `ccall …, cr, CAIRO_LINE_CAP_ROUND` |
| `cairo_set_line_join` | `void (cairo_t *cr, int join)` | `ccall …, cr, CAIRO_LINE_JOIN_ROUND` |
| `cairo_save` / `cairo_restore` | `void (cairo_t *cr)` | `ccall`: push / pop the drawing state |
| `cairo_translate` | `void (cairo_t *cr, double tx, double ty)` | `ccallf …, {cr}, {tx, ty}` |
| `cairo_scale` | `void (cairo_t *cr, double sx, double sy)` | `ccallf …, {cr}, {sx, sy}` |
| `cairo_rotate` | `void (cairo_t *cr, double angle)` | `ccallf …, {cr}, {angle}` |
| `cairo_select_font_face` | `void (cairo_t *cr, const char *family, int slant, int weight)` | `ccall …, cr, family, 0, 1` (normal, bold) |
| `cairo_set_font_size` | `void (cairo_t *cr, double size)` | `ccallf …, {cr}, {14.0}` |
| `cairo_show_text` | `void (cairo_t *cr, const char *utf8)` | `ccall`: text at the current point (its baseline) |
| `cairo_image_surface_create` | `cairo_surface_t *(int format, int width, int height)` | `ccall …, CAIRO_FORMAT_ARGB32, w, h` |
| `cairo_create` | `cairo_t *(cairo_surface_t *s)` | `ccall`: a context that draws on the surface |
| `cairo_destroy` | `void (cairo_t *cr)` | `ccall`: free a context you created (not the one `draw` gives you) |
| `cairo_surface_write_to_png` | `int (cairo_surface_t *s, const char *filename)` | `ccall`: `eax` = 0 on success |
| `cairo_surface_destroy` | `void (cairo_surface_t *s)` | `ccall` |

## Constants and event offsets
- `GTK_WINDOW_TOPLEVEL`, `GTK_ORIENTATION_*`, `GTK_WIN_POS_CENTER`, the `GDK_*_MASK` event masks and the `gdk_ev_*` offsets into mouse events: [[GTK and GDK Constants]].
- `CAIRO_*`, `M_PI`, `M_TWO_PI`: [[Cairo Constants]].
- Mouse event layouts, including scroll and key events: [[g_signal_connect#Handler signatures]].

## Minimal program
```nasm
; l_gtk.asm - gtk.inc: a window with one button
%include "gtk.inc"

cstr title,       "Hello GTK"
cstr button_text, "Say hello"
cstr hello,       "Hello from a NASM signal handler", 10
cstr sig_clicked, "clicked"
cstr sig_destroy, "destroy"

section .text
global main

; void on_clicked(GtkButton *button, gpointer data)
cfunc on_clicked
    ccall g_print, hello
cret

cfunc main
    ccall gtk_init, 0, 0
    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax                                ; r12 = window
    ccall gtk_window_set_title, r12, title
    ccall gtk_window_set_default_size, r12, 300, 100
    g_signal_connect r12, sig_destroy, gtk_main_quit, NULL

    ccall gtk_button_new_with_label, button_text
    mov r13, rax                                ; r13 = button
    g_signal_connect r13, sig_clicked, on_clicked, NULL
    ccall gtk_container_add, r12, r13

    ccall gtk_widget_show_all, r12
    ccall gtk_main                              ; runs until gtk_main_quit
    xor eax, eax
cret
```
`tools/nkbuild l_gtk.asm` links it with `gcc -no-pie … -lgtk-3 -lgdk-3 … -lcairo … -lglib-2.0`. Running it opens a 300×100 window; each click prints `Hello from a NASM signal handler` on the terminal, and closing the window ends the program.

For a Cairo program that runs without a window (and writes a PNG), see [[Cairo Constants]].

## Notes
- **Handlers are C callbacks**: write them with [[cfunc]]/[[cret]] and return a value from event handlers. Details per signal in [[g_signal_connect]].
- **Widget pointers are 64-bit.** Keep them in r12–r15 or `resq` variables, and pass a variable with `qword [var]`.
- Functions not declared here work the same way: add an `extern` line for them (`extern gtk_spin_button_new`) and look up the prototype in the GTK 3 documentation. Each `enum` argument is an `int`.
- `gtk_main` needs a display. Over SSH or in a plain console it fails with `cannot open display`.

## See also
- [[Recipe - GTK Application]]
- [[Recipe - Drawing with Cairo]]
- [[Example - gtk_hello]], [[Example - paint]]
- [[ccall.inc]], [[ccallf]]
