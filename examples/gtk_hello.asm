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
