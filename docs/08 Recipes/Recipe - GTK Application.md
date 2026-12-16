---
tags: [recipe, layer/gtk, layer/ccall]
---
# Recipe - GTK Application

**Goal:** a GTK 3 window with the usual pieces: a text entry, buttons, a label that shows results, nested boxes for layout, and callbacks that read the entry and update the label.

## The program

Type a name, press Greet (or Enter in the entry), and the label greets you and counts the greetings. Clear empties the entry.

```nasm
; greeter.asm - GTK 3: type a name, press Greet (or Enter), see a greeting
%include "gtk.inc"

section .rodata
cstr win_title,   "Greeter"
cstr prompt_text, "Your name:"
cstr start_text,  "Type a name and press Greet."
cstr greet_text,  "Greet"
cstr clear_text,  "Clear"
cstr empty_text,  ""
cstr fmt_greet,   "Hello, %s! (greeting #%lu)"
cstr fmt_nobody,  "Please type a name first."
cstr sig_destroy, "destroy"
cstr sig_clicked, "clicked"
cstr sig_activate, "activate"

section .bss
entry:   resq 1                 ; GtkWidget* we need inside callbacks
label:   resq 1
count:   resq 1
textbuf: resb 256

section .text
global main

; void on_greet(GtkWidget *widget, gpointer data)
;   connected to the button's "clicked" and the entry's "activate" (Enter)
cfunc on_greet
    ccall gtk_entry_get_text, qword [entry]     ; rax = const char*, owned by GTK
    cmp byte [rax], 0
    je .nobody
    inc qword [count]
    ccall g_snprintf, textbuf, 256, fmt_greet, rax, qword [count]
    ccall gtk_label_set_text, qword [label], textbuf
    jmp .done
.nobody:
    ccall gtk_label_set_text, qword [label], fmt_nobody
.done:
cret

; void on_clear(GtkWidget *widget, gpointer data)
cfunc on_clear
    ccall gtk_entry_set_text, qword [entry], empty_text
    ccall gtk_label_set_text, qword [label], start_text
    ccall gtk_widget_grab_focus, qword [entry]
cret

cfunc main
    ccall gtk_init, 0, 0

    ; window
    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax                                ; r12 = window
    ccall gtk_window_set_title, r12, win_title
    ccall gtk_window_set_default_size, r12, 380, 120
    ccall gtk_container_set_border_width, r12, 12
    g_signal_connect r12, sig_destroy, gtk_main_quit, 0

    ; vertical box: [row with prompt + entry] [label] [row with buttons]
    ccall gtk_box_new, GTK_ORIENTATION_VERTICAL, 8
    mov r13, rax                                ; r13 = vbox
    ccall gtk_container_add, r12, r13

    ; row 1: "Your name:" + entry
    ccall gtk_box_new, GTK_ORIENTATION_HORIZONTAL, 6
    mov r14, rax                                ; r14 = hbox
    ccall gtk_box_pack_start, r13, r14, FALSE, FALSE, 0
    ccall gtk_label_new, prompt_text
    ccall gtk_box_pack_start, r14, rax, FALSE, FALSE, 0
    ccall gtk_entry_new
    mov [entry], rax
    ccall gtk_box_pack_start, r14, rax, TRUE, TRUE, 0
    g_signal_connect qword [entry], sig_activate, on_greet, 0

    ; row 2: the output label
    ccall gtk_label_new, start_text
    mov [label], rax
    ccall gtk_box_pack_start, r13, rax, TRUE, TRUE, 0

    ; row 3: buttons, packed from the right
    ccall gtk_box_new, GTK_ORIENTATION_HORIZONTAL, 6
    mov r14, rax
    ccall gtk_box_pack_start, r13, r14, FALSE, FALSE, 0
    ccall gtk_button_new_with_label, greet_text
    mov r15, rax
    g_signal_connect r15, sig_clicked, on_greet, 0
    ccall gtk_box_pack_end, r14, r15, FALSE, FALSE, 0
    ccall gtk_button_new_with_label, clear_text
    mov r15, rax
    g_signal_connect r15, sig_clicked, on_clear, 0
    ccall gtk_box_pack_end, r14, r15, FALSE, FALSE, 0

    ccall gtk_widget_show_all, r12
    ccall gtk_main
    xor eax, eax
cret
```

```sh
tools/nkbuild greeter.asm && build/greeter
```

The window:

```text
+-- Greeter -----------------------------------+
|  Your name: [Ada_____________________]       |
|                                              |
|        Hello, Ada! (greeting #2)             |
|                                              |
|                          [Clear] [Greet]     |
+----------------------------------------------+
```

The callbacks were checked without showing the window: gdb stops the program at `gtk_widget_show_all` (all widgets exist, nothing is on screen yet), calls the handlers by hand and reads the results.

```sh
gdb -q -batch -ex 'break gtk_widget_show_all' -ex run \
  -ex 'call (void)gtk_entry_set_text(*(void**)&entry, "Ada")' \
  -ex 'call (void)on_greet(0,0)' -ex 'call (void)on_greet(0,0)' \
  -ex 'print (char*)gtk_label_get_text(*(void**)&label)' \
  -ex 'call (void)on_clear(0,0)' \
  -ex 'print (char*)gtk_label_get_text(*(void**)&label)' -ex kill build/greeter
```
```text
$1 = 0x8f5900 "Hello, Ada! (greeting #2)"
$2 = 0x8f5b50 "Type a name and press Greet."
```

## Step by step

### 1. Strings and globals
Every string GTK receives, including signal names, is made with [[cstr]] (NUL-terminated). Widgets that callbacks need later (`entry`, `label`) are stored in `.bss`: a callback starts with fresh registers and cannot see `main`'s.

### 2. Initialise
`ccall gtk_init, 0, 0` before any other GTK call. The program is a `main` program, written with [[cfunc]] / [[cret]], and `nkbuild` links GTK because of `%include "gtk.inc"` ([[Building with nkbuild#Linking rules]]).

### 3. Window
`gtk_window_new(GTK_WINDOW_TOPLEVEL)` returns the window. Keep it in a callee-saved register (`r12`): the next [[ccall]] clobbers `rax`. Connect `"destroy"` to `gtk_main_quit` with [[g_signal_connect]], or closing the window leaves the program running.

### 4. Layout with boxes
A window holds one child, so the layout is a tree of boxes:

```text
window
 └─ vbox (vertical, 8 px spacing)
     ├─ hbox: label "Your name:"  +  entry (expands)
     ├─ result label (expands)
     └─ hbox: [Clear] [Greet]  (packed from the right with gtk_box_pack_end)
```

`gtk_box_new(orientation, spacing)` makes a box. `gtk_box_pack_start(box, child, expand, fill, padding)` adds a child at the start (top or left); `gtk_box_pack_end` adds it at the end (bottom or right), so the first one packed ends up rightmost. `expand = TRUE` gives the child a share of extra space; `fill = TRUE` makes it fill that share. Orientation constants are in [[GTK and GDK Constants]].

### 5. Entry
`gtk_entry_new` makes a one-line text field. `gtk_entry_get_text(entry)` returns a `const char*` that belongs to GTK: read it, do not free or modify it, and do not keep it after the text changes. `gtk_entry_set_text` replaces the text. Its `"activate"` signal fires when the user presses Enter in it; connecting it to the same handler as the button makes Enter work like Greet.

### 6. Callbacks
A `"clicked"` or `"activate"` handler is `void handler(GtkWidget *widget, gpointer data)`: widget in `rdi`, data in `rsi`. Write it with [[cfunc]] / [[cret]], which save `rbx`, `rbp`, `r12`-`r15` as the C ABI requires. [[ccall]] realigns the stack, so calls inside a callback are safe whatever state GTK left the stack in ([[Stack Alignment]]).

### 7. Updating a label with formatted text
```nasm
    ccall g_snprintf, textbuf, 256, fmt_greet, rax, qword [count]
    ccall gtk_label_set_text, qword [label], textbuf
```
`g_snprintf(buffer, size, format, ...)` works like C's `snprintf` and never writes past `size` bytes. `%s` takes a `char*` (here the entry text, still in `rax`), `%lu` an unsigned 64-bit number. `ccall` sets `al = 0`, which variadic functions need; for `%f` with doubles use [[ccallf]]. `gtk_label_set_text` copies the string, so the buffer can be reused next time.

### 8. Run
`gtk_widget_show_all(window)` shows the window and all its children; `gtk_main` runs the event loop until `gtk_main_quit`. Then return 0 from `main`.

## Variations

- **Focus:** `gtk_widget_grab_focus(entry)` puts the cursor in the entry (used in `on_clear`).
- **Disable a button:** `ccall gtk_widget_set_sensitive, widget, FALSE`.
- **A checkbox:** `gtk_check_button_new_with_label`, then `gtk_toggle_button_get_active(check)` returns 1 or 0 in `eax`; its signal is `"toggled"`.
- **A grid instead of boxes:** `gtk_grid_new`, then `gtk_grid_attach(grid, child, column, row, width, height)`; spacing with `gtk_grid_set_row_spacing` / `gtk_grid_set_column_spacing`.
- **Bold or coloured text:** `gtk_label_set_markup(label, "<b>bold</b>")` uses Pango markup.
- **Multi-line text:** `gtk_text_view_new` inside `gtk_scrolled_window_new(0, 0)`; set its text with `gtk_text_view_get_buffer` and `gtk_text_buffer_set_text(buffer, text, -1)`.
- **A timer:** `ccall g_timeout_add, 1000, on_tick, 0` calls `on_tick(data)` every second for as long as it returns `TRUE` in `eax`.
- **Pass data instead of globals:** the last argument of `g_signal_connect` arrives in `rsi` (in `rdx` for event handlers, which get the event in `rsi`).
- **A function gtk.inc does not declare:** add an `extern` line for it in your program, for example `extern gtk_label_get_text`. Every symbol in the GTK libraries is available because they are linked anyway.

All the GTK functions used above are declared in [[gtk.inc]].

## See also
- [[Example - gtk_hello]]
- [[Recipe - Drawing with Cairo]]
- [[gtk.inc]], [[g_signal_connect]], [[ccall]], [[cfunc]]
- [[Recipe - Call Any C Function]]
- [[Debugging with edb and gdb]]
