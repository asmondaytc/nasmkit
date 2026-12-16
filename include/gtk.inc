; =============================================================================
;  gtk.inc - GTK 3 from NASM                                        (nasmkit)
; =============================================================================
;  Program must define "global main". nkbuild links `pkg-config --libs
;  gtk+-3.0` when it sees this include. All calls go through ccall.
;
;    ccall gtk_init, 0, 0
;    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL      ; rax = GtkWidget*
;    g_signal_connect rax, sig_destroy, gtk_main_quit, 0
;    ccall gtk_widget_show_all, rbx
;    ccall gtk_main
;
;  Signal handlers are plain functions: handler(GtkWidget *w, gpointer data)
;  arrive in rdi, rsi. Preserve rbx, rbp, r12-r15 (cfunc/cret do it).
; =============================================================================

%ifndef NASMKIT_GTK_INC
%define NASMKIT_GTK_INC

%include "ccall.inc"

; core / main loop
extern gtk_init, gtk_main, gtk_main_quit, g_signal_connect_data
extern g_timeout_add, g_idle_add, g_snprintf, g_free, g_print

; widgets (generic)
extern gtk_widget_show, gtk_widget_show_all, gtk_widget_hide
extern gtk_widget_destroy, gtk_widget_set_sensitive, gtk_widget_set_size_request
extern gtk_widget_queue_draw, gtk_widget_grab_focus

; windows & dialogs
extern gtk_window_new, gtk_window_set_title, gtk_window_set_default_size
extern gtk_window_set_position, gtk_window_set_resizable
extern gtk_message_dialog_new, gtk_dialog_run

; containers & layout
extern gtk_container_add, gtk_container_set_border_width
extern gtk_box_new, gtk_box_pack_start, gtk_box_pack_end, gtk_box_set_spacing
extern gtk_grid_new, gtk_grid_attach, gtk_grid_set_row_spacing
extern gtk_grid_set_column_spacing

; common widgets
extern gtk_label_new, gtk_label_set_text, gtk_label_set_markup
extern gtk_button_new_with_label, gtk_button_set_label
extern gtk_entry_new, gtk_entry_get_text, gtk_entry_set_text
extern gtk_check_button_new_with_label, gtk_toggle_button_get_active
extern gtk_text_view_new, gtk_text_view_get_buffer
extern gtk_text_buffer_set_text, gtk_scrolled_window_new
extern gtk_drawing_area_new

%define GTK_WINDOW_TOPLEVEL        0
%define GTK_ORIENTATION_HORIZONTAL 0
%define GTK_ORIENTATION_VERTICAL   1
%define GTK_WIN_POS_CENTER         1

; g_signal_connect INSTANCE, "signal"-label, HANDLER, DATA
;   (in C this is a macro over g_signal_connect_data, so it is here too)
%macro g_signal_connect 4.nolist
  ccall g_signal_connect_data, %1, %2, %3, %4, 0, 0
%endmacro

%endif ; NASMKIT_GTK_INC
