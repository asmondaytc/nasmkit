---
tags: [example, layer/gtk, layer/ccall]
source: examples/gtk_hello.asm
---
# Example - gtk_hello

A GTK 3 window with a label and two buttons. "Click me" counts clicks and shows the count in the label; "Quit" and the window's close button end the program.

**Shows:** the structure of every GTK program (init, build widgets, connect signals, run the main loop), [[ccall]], [[g_signal_connect]], a callback written with [[cfunc]] / [[cret]], formatting text with `g_snprintf`, widget pointers kept in `.bss`.

## Build and run

```sh
make run-gtk_hello
# or
tools/nkbuild examples/gtk_hello.asm && examples/build/gtk_hello
```

`nkbuild` sees `%include "gtk.inc"` and links with `gcc -no-pie` and `pkg-config --libs gtk+-3.0` ([[Building with nkbuild#Linking rules]]). F5 in Lite XL builds and runs it; the window opens on your desktop.

The window: a label "Written in NASM. Click the button.", then a "Click me" button and a "Quit" button. After three clicks the label reads `Clicked 3 time(s)`. The program prints nothing to the terminal.

`make test` checks the callback without a mouse: it stops the program in `gtk_main` under gdb, calls `on_click` and reads the text buffer, which then holds `"Clicked 1 time(s)"` ([[Running the Tests]]).

## The source

```nasm
; gtk_hello.asm - a GTK 3 window with a label and a click counter.

%include "gtk.inc"

section .rodata
cstr win_title,   "nasmkit + GTK"
cstr label_text,  "Written in NASM. Click the button."
cstr button_text, "Click me"
cstr quit_text,   "Quit"
cstr fmt_clicks,  "Clicked %lu time(s)"
cstr sig_clicked, "clicked"
cstr sig_destroy, "destroy"

section .bss
label:  resq 1
clicks: resq 1
textbuf: resb 64

section .text
global main

; void on_click(GtkWidget *button, gpointer data)
cfunc on_click
    inc qword [clicks]
    ccall g_snprintf, textbuf, 64, fmt_clicks, qword [clicks]
    ccall gtk_label_set_text, qword [label], textbuf
cret

cfunc main
    ccall gtk_init, 0, 0

    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax                                    ; r12 = window
    ccall gtk_window_set_title, r12, win_title
    ccall gtk_window_set_default_size, r12, 360, 140
    ccall gtk_window_set_position, r12, GTK_WIN_POS_CENTER
    ccall gtk_container_set_border_width, r12, 16
    g_signal_connect r12, sig_destroy, gtk_main_quit, 0

    ccall gtk_box_new, GTK_ORIENTATION_VERTICAL, 10
    mov r13, rax                                    ; r13 = vbox
    ccall gtk_container_add, r12, r13

    ccall gtk_label_new, label_text
    mov [label], rax
    ccall gtk_box_pack_start, r13, rax, TRUE, TRUE, 0

    ccall gtk_button_new_with_label, button_text
    mov r14, rax
    g_signal_connect r14, sig_clicked, on_click, 0
    ccall gtk_box_pack_start, r13, r14, FALSE, FALSE, 0

    ccall gtk_button_new_with_label, quit_text
    mov r14, rax
    g_signal_connect r14, sig_clicked, gtk_main_quit, 0
    ccall gtk_box_pack_start, r13, r14, FALSE, FALSE, 0

    ccall gtk_widget_show_all, r12
    ccall gtk_main

    xor eax, eax
cret
```

## Walkthrough

### Strings
Every string GTK sees, including signal names such as `"clicked"`, must be NUL-terminated, so all are made with [[cstr]].

### Globals for callbacks
`label` holds the `GtkWidget*` of the label because `on_click` needs it later, and registers do not survive from `main` into a callback. `textbuf` is the 64-byte buffer the message is formatted into.

### The callback
```nasm
cfunc on_click
    inc qword [clicks]
    ccall g_snprintf, textbuf, 64, fmt_clicks, qword [clicks]
    ccall gtk_label_set_text, qword [label], textbuf
cret
```
GTK calls `on_click(button, data)` when the button is clicked, with the button in `rdi` and the user data (here 0) in `rsi`. A callback is an ordinary C-ABI function: it must keep `rbx`, `rbp` and `r12`-`r15` intact. [[cfunc]] and [[cret]] save and restore them, so the body can use them freely. [[ccall]] aligns the stack itself, so a callback does not need to care how GTK left it ([[Stack Alignment]]).

`g_snprintf` is GLib's `snprintf`: buffer, size, format, values. `%lu` prints an unsigned 64-bit value. It is variadic; `ccall` sets `al = 0` (no floating-point arguments), which variadic functions require. `gtk_label_set_text` copies the text, so the buffer can be reused.

### main: initialise
`gtk_init(NULL, NULL)` must come before any other GTK call. The two zeros mean "no command-line arguments to inspect".

### The window
`gtk_window_new` returns the window pointer in `rax`; it goes into `r12` because the next `ccall` clobbers `rax` ([[Clobbered Registers]]). The following calls set the title, size, position and the space around the contents. All constants (`GTK_WINDOW_TOPLEVEL`, `GTK_WIN_POS_CENTER`) are in [[GTK and GDK Constants]].

### Ending the program
```nasm
    g_signal_connect r12, sig_destroy, gtk_main_quit, 0
```
[[g_signal_connect]] `INSTANCE, SIGNAL, HANDLER, DATA` calls `HANDLER` whenever `INSTANCE` emits the signal. When the window is closed it emits `"destroy"`; connecting that to `gtk_main_quit` makes `gtk_main` return. Without it the window disappears but the program keeps running. A library function can be a handler directly, as here and for the Quit button.

### Layout
A window holds one child. `gtk_box_new(GTK_ORIENTATION_VERTICAL, 10)` makes a box that stacks its children with 10 pixels between them, and `gtk_container_add` puts it in the window. `gtk_box_pack_start(box, child, expand, fill, padding)` adds children top to bottom: the label gets `TRUE, TRUE` (takes the extra space), the buttons `FALSE, FALSE` (stay their natural height).

### Showing and running
`gtk_widget_show_all` makes the window and everything in it visible. `gtk_main` runs the event loop: it waits for input and calls handlers, and returns only after `gtk_main_quit`. `main` then returns 0.

## Things to try

1. Add a "Reset" button that sets `clicks` to 0 and the label back to the start text.
2. Disable the Click me button after 10 clicks: `ccall gtk_widget_set_sensitive, rdi, FALSE` inside `on_click` (`rdi` is the button; save it in `r12` first, the `ccall`s clobber it).
3. Use `gtk_label_set_markup` instead of `set_text` and a format like `"<b>%lu</b> clicks"` for bold text.
4. Pass the label as the `DATA` argument of `g_signal_connect` instead of using a global; it arrives in `rsi`.
5. Add a text entry and greet the name typed into it: [[Recipe - GTK Application]].

## See also
- [[gtk.inc]]: every declared GTK function and constant
- [[Recipe - GTK Application]]
- [[Example - paint]]: drawing and mouse input
- [[Recipe - Call Any C Function]]
