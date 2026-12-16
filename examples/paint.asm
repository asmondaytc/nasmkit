; paint.asm - draw with the mouse in a GTK 3 window, rendered with Cairo.
;   left drag:   draw          right click:  next color
;   mouse wheel: brush size    Clear button: empty the canvas
; Shows: GtkDrawingArea + "draw" signal, mouse events, double arguments
; through ccallf, reading doubles straight out of GDK event structs.

%include "gtk.inc"

%define MAX_POINTS 200000
%define NCOLORS    6
%define MIN_WIDTH  1
%define MAX_WIDTH  60

; one recorded point: 24 bytes
struc Pt
  .x:     resq 1                ; double
  .y:     resq 1                ; double
  .start: resq 1                ; 0 = continues stroke, else stroke start:
                                ;   bits 0-7 = 1 + color, bits 8+ = width
endstruc

section .rodata
cstr win_title,   "nasmkit paint  -  left: draw   right: color   wheel: size"
cstr clear_text,  "Clear"
cstr sig_destroy, "destroy"
cstr sig_draw,    "draw"
cstr sig_press,   "button-press-event"
cstr sig_motion,  "motion-notify-event"
cstr sig_scroll,  "scroll-event"
cstr sig_clicked, "clicked"

palette:                        ; r, g, b as doubles
    dq 0.10, 0.10, 0.12         ; ink
    dq 0.85, 0.15, 0.15         ; red
    dq 0.10, 0.55, 0.20         ; green
    dq 0.15, 0.35, 0.85         ; blue
    dq 0.95, 0.60, 0.05         ; orange
    dq 0.55, 0.20, 0.70         ; purple

section .bss
points:  resb Pt_size * MAX_POINTS
npoints: resq 1
color:   resq 1
section .data
brush:   dq 6                   ; brush width in pixels
section .bss
area:    resq 1

section .text
global main

; -----------------------------------------------------------------------------
; add_point(event*, start_flag) - append event's x/y; start_flag 0 or 1+color
; -----------------------------------------------------------------------------
add_point:
    mov rax, [npoints]
    cmp rax, MAX_POINTS
    jae .full
    imul rax, rax, Pt_size
    lea rcx, [points]
    add rcx, rax
    mov rax, [rdi + gdk_ev_x]   ; copy the doubles bit for bit
    mov [rcx + Pt.x], rax
    mov rax, [rdi + gdk_ev_y]
    mov [rcx + Pt.y], rax
    mov [rcx + Pt.start], rsi
    inc qword [npoints]
.full:
    ret

; gboolean on_press(GtkWidget *w, GdkEventButton *ev, gpointer data)
cfunc on_press
    mov r12, rdi
    mov eax, [rsi + gdk_ev_button]
    cmp eax, 3
    je .next_color
    cmp eax, 1
    jne .done
    mov rdi, rsi
    mov rsi, [brush]
    shl rsi, 8
    or rsi, [color]
    inc rsi                     ; start of stroke: width << 8 | (1 + color)
    call add_point
    ccall gtk_widget_queue_draw, r12
    jmp .done
.next_color:
    mov rax, [color]
    inc rax
    cmp rax, NCOLORS
    jb .store
    xor eax, eax
.store:
    mov [color], rax
.done:
    mov eax, TRUE               ; handled
cret

; gboolean on_motion(GtkWidget *w, GdkEventMotion *ev, gpointer data)
;   only delivered while button 1 is held (GDK_BUTTON1_MOTION_MASK)
cfunc on_motion
    mov r12, rdi
    mov rdi, rsi
    xor esi, esi                ; continue the stroke
    call add_point
    ccall gtk_widget_queue_draw, r12
    mov eax, TRUE
cret

; gboolean on_scroll(GtkWidget *w, GdkEventScroll *ev, gpointer data)
%define gdk_scroll_direction 44 ; dword: 0 up, 1 down
cfunc on_scroll
    mov rax, [brush]
    cmp dword [rsi + gdk_scroll_direction], 0
    je .up
    cmp dword [rsi + gdk_scroll_direction], 1
    jne .done
    cmp rax, MIN_WIDTH
    jbe .done
    dec rax
    jmp .store
.up:
    cmp rax, MAX_WIDTH
    jae .done
    inc rax
.store:
    mov [brush], rax
.done:
    mov eax, TRUE
cret

; gboolean on_draw(GtkWidget *w, cairo_t *cr, gpointer data)
cfunc on_draw
    mov r12, rsi                ; r12 = cairo context

    ccallf cairo_set_source_rgb, {r12}, {1.0, 1.0, 0.98}
    ccall cairo_paint, r12
    ccall cairo_set_line_cap, r12, CAIRO_LINE_CAP_ROUND
    ccall cairo_set_line_join, r12, CAIRO_LINE_JOIN_ROUND

    lea rbx, [points]           ; rbx = current point
    mov r13, [npoints]
    imul r13, r13, Pt_size
    add r13, rbx                ; r13 = end
    xor r14d, r14d              ; r14 = 1 once a stroke is open
.point:
    cmp rbx, r13
    jae .finish
    mov r15, [rbx + Pt.start]
    test r15, r15
    jz .continue
    ; new stroke: finish the previous one, pick its color, move there
    test r14, r14
    jz .no_prev
    ccall cairo_stroke, r12
.no_prev:
    mov r14d, 1
    mov rax, r15
    shr rax, 8                  ; width
    cvtsi2sd xmm0, rax
    ccallf cairo_set_line_width, {r12}, {xmm0}
    and r15, 0xFF
    dec r15                     ; color index
    imul r15, r15, 24
    lea rax, [palette]
    add r15, rax
    ccallf cairo_set_source_rgb, {r12}, {qword [r15], qword [r15 + 8], qword [r15 + 16]}
    ccallf cairo_move_to, {r12}, {qword [rbx + Pt.x], qword [rbx + Pt.y]}
.continue:                      ; (a lone click draws a dot: zero-length line)
    ccallf cairo_line_to, {r12}, {qword [rbx + Pt.x], qword [rbx + Pt.y]}
    add rbx, Pt_size
    jmp .point
.finish:
    test r14, r14
    jz .done
    ccall cairo_stroke, r12
.done:
    mov eax, FALSE
cret

; void on_clear(GtkButton *b, gpointer data)
cfunc on_clear
    mov qword [npoints], 0
    ccall gtk_widget_queue_draw, qword [area]
cret

cfunc main
    ccall gtk_init, 0, 0

    ccall gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov r12, rax                                    ; r12 = window
    ccall gtk_window_set_title, r12, win_title
    ccall gtk_window_set_default_size, r12, 800, 600
    g_signal_connect r12, sig_destroy, gtk_main_quit, 0

    ccall gtk_box_new, GTK_ORIENTATION_VERTICAL, 0
    mov r13, rax                                    ; r13 = vbox
    ccall gtk_container_add, r12, r13

    ccall gtk_drawing_area_new
    mov [area], rax
    mov r14, rax
    ccall gtk_widget_add_events, r14, GDK_BUTTON_PRESS_MASK | GDK_BUTTON1_MOTION_MASK | GDK_SCROLL_MASK
    g_signal_connect r14, sig_draw, on_draw, 0
    g_signal_connect r14, sig_press, on_press, 0
    g_signal_connect r14, sig_motion, on_motion, 0
    g_signal_connect r14, sig_scroll, on_scroll, 0
    ccall gtk_box_pack_start, r13, r14, TRUE, TRUE, 0

    ccall gtk_button_new_with_label, clear_text
    mov r14, rax
    g_signal_connect r14, sig_clicked, on_clear, 0
    ccall gtk_box_pack_start, r13, r14, FALSE, FALSE, 0

    ccall gtk_widget_show_all, r12
    ccall gtk_main
    xor eax, eax
cret
