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

extern gtk_widget_add_events, gtk_widget_get_allocated_width
extern gtk_widget_get_allocated_height

; Cairo drawing (the "draw" signal hands you a cairo_t*). Coordinates,
; colors and sizes are doubles: call these with ccallf.
extern cairo_set_source_rgb, cairo_set_source_rgba, cairo_paint
extern cairo_move_to, cairo_line_to, cairo_rel_line_to, cairo_close_path
extern cairo_rectangle, cairo_arc, cairo_stroke, cairo_fill
extern cairo_stroke_preserve, cairo_fill_preserve, cairo_new_path
extern cairo_set_line_width, cairo_set_line_cap, cairo_set_line_join
extern cairo_save, cairo_restore, cairo_translate, cairo_scale, cairo_rotate
extern cairo_select_font_face, cairo_set_font_size, cairo_show_text
extern cairo_image_surface_create, cairo_create, cairo_destroy
extern cairo_surface_write_to_png, cairo_surface_destroy

%define CAIRO_LINE_CAP_BUTT    0
%define CAIRO_LINE_CAP_ROUND   1
%define CAIRO_LINE_JOIN_ROUND  1
%define CAIRO_FORMAT_ARGB32    0
%define M_PI                   3.14159265358979323846
%define M_TWO_PI               6.28318530717958647692

; GDK event masks for gtk_widget_add_events
%define GDK_POINTER_MOTION_MASK  (1 << 2)
%define GDK_BUTTON_MOTION_MASK   (1 << 4)
%define GDK_BUTTON1_MOTION_MASK  (1 << 5)
%define GDK_BUTTON_PRESS_MASK    (1 << 8)
%define GDK_BUTTON_RELEASE_MASK  (1 << 9)
%define GDK_KEY_PRESS_MASK       (1 << 10)
%define GDK_SCROLL_MASK          (1 << 21)

; GdkEventButton / GdkEventMotion field offsets (x86-64, GTK 3)
%define gdk_ev_type      0      ; dword
%define gdk_ev_x        24      ; double, widget coordinates
%define gdk_ev_y        32      ; double
%define gdk_ev_state    48      ; dword: modifier / button mask
%define gdk_ev_button   52      ; dword: 1 left, 2 middle, 3 right (button events)

; text buffers (GtkTextView's model)
extern gtk_text_buffer_get_bounds, gtk_text_buffer_get_text
extern gtk_text_buffer_get_modified, gtk_text_buffer_set_modified
extern gtk_text_buffer_get_char_count
extern gtk_text_view_set_monospace, gtk_text_view_set_wrap_mode
extern gtk_text_view_set_left_margin, gtk_text_view_set_right_margin
extern gtk_widget_set_vexpand, gtk_widget_set_hexpand

; dialogs
extern gtk_file_chooser_native_new, gtk_native_dialog_run
extern gtk_file_chooser_get_filename, gtk_file_chooser_set_do_overwrite_confirmation
extern gtk_message_dialog_format_secondary_text
extern g_object_unref

%define GTK_TEXT_ITER_SIZE          80      ; sizeof(GtkTextIter): reserve this
%define GTK_WRAP_NONE               0
%define GTK_WRAP_WORD               2
%define GTK_FILE_CHOOSER_ACTION_OPEN 0
%define GTK_FILE_CHOOSER_ACTION_SAVE 1
%define GTK_RESPONSE_ACCEPT        -3
%define GTK_RESPONSE_YES           -8
%define GTK_RESPONSE_NO            -9
%define GTK_DIALOG_MODAL            1
%define GTK_MESSAGE_INFO            0
%define GTK_MESSAGE_WARNING         1
%define GTK_MESSAGE_QUESTION        2
%define GTK_MESSAGE_ERROR           3
%define GTK_BUTTONS_OK              1
%define GTK_BUTTONS_YES_NO          4

; GdkEventKey ("key-press-event"): state and keyval
%define gdk_key_state              24      ; dword: modifier mask
%define gdk_key_keyval             28      ; dword: GDK_KEY_* value
%define GDK_SHIFT_MASK             (1 << 0)
%define GDK_CONTROL_MASK           (1 << 2)
%define GDK_MOD1_MASK              (1 << 3)        ; Alt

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
