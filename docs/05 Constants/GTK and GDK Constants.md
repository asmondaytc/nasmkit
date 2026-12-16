---
tags: [constants]
source: include/gtk.inc, include/ccall.inc
---
# GTK and GDK Constants

GTK enums, GDK event masks and the field offsets of GDK mouse events, from [[gtk.inc]], plus the C truth values from [[ccall.inc]].

## C values
Defined in `ccall.inc`, so available with every C layer.

| Name | Value | Meaning |
|---|---|---|
| `TRUE` | 1 | C `true`, GLib `gboolean` TRUE |
| `FALSE` | 0 | C `false` |
| `NULL` | 0 | null pointer |

## GTK enums
| Name | Value | Used with |
|---|---|---|
| `GTK_WINDOW_TOPLEVEL` | 0 | `gtk_window_new`: a normal window |
| `GTK_ORIENTATION_HORIZONTAL` | 0 | `gtk_box_new`: children side by side |
| `GTK_ORIENTATION_VERTICAL` | 1 | `gtk_box_new`: children stacked |
| `GTK_WIN_POS_CENTER` | 1 | `gtk_window_set_position`: center on screen |
| `GTK_WRAP_NONE` | 0 | `gtk_text_view_set_wrap_mode`: no wrapping |
| `GTK_WRAP_WORD` | 2 | `gtk_text_view_set_wrap_mode`: wrap between words |
| `GTK_FILE_CHOOSER_ACTION_OPEN` | 0 | `gtk_file_chooser_native_new`: pick an existing file |
| `GTK_FILE_CHOOSER_ACTION_SAVE` | 1 | `gtk_file_chooser_native_new`: choose a name to save to |
| `GTK_RESPONSE_ACCEPT` | -3 | result of `gtk_native_dialog_run`: the user chose a file |
| `GTK_RESPONSE_YES` | -8 | result of `gtk_dialog_run` with Yes/No buttons |
| `GTK_RESPONSE_NO` | -9 | the same, No |
| `GTK_DIALOG_MODAL` | 1 | `gtk_message_dialog_new` flags: block the parent window |
| `GTK_MESSAGE_INFO` | 0 | message dialog type |
| `GTK_MESSAGE_WARNING` | 1 | message dialog type |
| `GTK_MESSAGE_QUESTION` | 2 | message dialog type |
| `GTK_MESSAGE_ERROR` | 3 | message dialog type |
| `GTK_BUTTONS_OK` | 1 | message dialog buttons: OK |
| `GTK_BUTTONS_YES_NO` | 4 | message dialog buttons: Yes and No |

## Sizes
| Name | Value | Meaning |
|---|---|---|
| `GTK_TEXT_ITER_SIZE` | 80 | bytes to reserve for a `GtkTextIter` (a struct GTK fills in, e.g. `gtk_text_buffer_get_bounds`); keep it 8-aligned (`alignb 16` is safe) |

## GDK event masks
Pass to `gtk_widget_add_events` (OR several together) so that a widget, typically a `GtkDrawingArea`, receives mouse and key events. Without the mask the matching signal never fires.

| Name | Value | Enables |
|---|---|---|
| `GDK_POINTER_MOTION_MASK` | 1 << 2 (0x4) | `motion-notify-event` on every mouse move |
| `GDK_BUTTON_MOTION_MASK` | 1 << 4 (0x10) | `motion-notify-event` only while any button is held |
| `GDK_BUTTON1_MOTION_MASK` | 1 << 5 (0x20) | `motion-notify-event` only while the left button is held |
| `GDK_BUTTON_PRESS_MASK` | 1 << 8 (0x100) | `button-press-event` |
| `GDK_BUTTON_RELEASE_MASK` | 1 << 9 (0x200) | `button-release-event` |
| `GDK_KEY_PRESS_MASK` | 1 << 10 (0x400) | `key-press-event` (on widgets other than the window) |
| `GDK_SCROLL_MASK` | 1 << 21 (0x200000) | `scroll-event` |

```nasm
    ccall gtk_widget_add_events, r14, GDK_BUTTON_PRESS_MASK | GDK_BUTTON1_MOTION_MASK | GDK_SCROLL_MASK
```

## GDK event field offsets
Event handlers receive a pointer to the event in `rsi`. These offsets are for `GdkEventButton` and `GdkEventMotion` (GTK 3, x86-64).

| Name | Value | Size | Field |
|---|---|---|---|
| `gdk_ev_type` | 0 | dword | event type |
| `gdk_ev_x` | 24 | double | x in widget coordinates |
| `gdk_ev_y` | 32 | double | y in widget coordinates |
| `gdk_ev_state` | 48 | dword | modifier keys and held buttons (button and motion events only) |
| `gdk_ev_button` | 52 | dword | button number: 1 left, 2 middle, 3 right (button events only) |

```nasm
; gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer data)
cfunc on_press
    cmp dword [rsi + gdk_ev_button], 3
    jne .done
    movsd xmm0, [rsi + gdk_ev_x]            ; doubles: use movsd, or copy as qwords
    cvttsd2si rax, xmm0                     ; integer pixel x
    ...
.done:
    mov eax, TRUE
cret
```

`GdkEventScroll` shares `gdk_ev_x`/`gdk_ev_y` but has its state at 40 and its direction at 44; `GdkEventKey` has its state at 24 and its key value at 28. Those offsets have no names in `gtk.inc`; the table in [[g_signal_connect#Handler signatures]] lists them.

Bits in `gdk_ev_state`: Shift 0x1, Ctrl 0x4, Alt 0x8, left button 0x100, middle 0x200, right 0x400.

## Key events
`GdkEventKey` (the `key-press-event` signal) has its own offsets, and the modifier bits have names:

| Name | Value | Meaning |
|---|---|---|
| `gdk_key_state` | 24 | dword: modifier keys held (`GDK_*_MASK` bits) |
| `gdk_key_keyval` | 28 | dword: the key, as a GDK key value (`'s'` = 0x73 for the S key; `'S'` with Shift) |
| `GDK_SHIFT_MASK` | 0x1 | Shift |
| `GDK_CONTROL_MASK` | 0x4 | Ctrl |
| `GDK_MOD1_MASK` | 0x8 | Alt (usually) |

All values above were checked against the GTK 3 C headers (`sizeof`, `offsetof`, enum values). `apps/notes` uses them for Ctrl+N/O/S/Q (see [[Application - notes]]).

## See also
- [[gtk.inc]]
- [[g_signal_connect]]
- [[Cairo Constants]]
- [[Example - paint]]
