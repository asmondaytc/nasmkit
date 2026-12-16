; {{NAME}}.asm - GTK 3 window

%include "gtk.inc"

section .rodata
cstr win_title,   "{{NAME}}"
cstr button_text, "Click me"
cstr sig_clicked, "clicked"
cstr sig_destroy, "destroy"
cstr clicked_msg, "clicked", 10

section .text
global main

; void on_click(GtkWidget *button, gpointer data)
cfunc on_click
    ccall g_print, clicked_msg
cret

cfunc main
    ccall gtk_init, 0, 0

    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax                                ; r12 = window
    ccall gtk_window_set_title, r12, win_title
    ccall gtk_window_set_default_size, r12, 400, 300
    g_signal_connect r12, sig_destroy, gtk_main_quit, 0

    ccall gtk_box_new, GTK_ORIENTATION_VERTICAL, 8
    mov r13, rax                                ; r13 = vbox
    ccall gtk_container_add, r12, r13

    ccall gtk_button_new_with_label, button_text
    mov r14, rax
    g_signal_connect r14, sig_clicked, on_click, 0
    ccall gtk_box_pack_start, r13, r14, FALSE, FALSE, 0

    ccall gtk_widget_show_all, r12
    ccall gtk_main
    xor eax, eax
cret
