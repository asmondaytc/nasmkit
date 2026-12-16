; main.asm - notes: a small text editor in GTK 3, written in assembly
;
;   notes [FILE]     New / Open / Save / Save As buttons, Ctrl+N/O/S/Q,
;                    title shows the file and a * for unsaved changes,
;                    asks before throwing changes away.

%include "proc.inc"
%include "gtk.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"
%include "notes.inc"
%include "debug.inc"

extern nk_errno_str

section .bss
window:  resq 1
titlebuf: resb 4200

section .text
global main

; update_title() - "file.txt * - notes" or "Untitled - notes"
proc update_title
    uses rbx
    lea rbx, [path]
    .if byte [path] != 0
        str_find rbx, "/"           ; show the base name only
        .while rax != 0
            lea rbx, [rax + 1]
            str_find rbx, "/"
        .endw
    .else
        lea rbx, [untitled]
    .endif
    invoke doc_modified
    .if rax
        sprint titlebuf, 4200, "%s * - notes", rbx
    .else
        sprint titlebuf, 4200, "%s - notes", rbx
    .endif
    invoke gtk_window_set_title, qword [window], titlebuf
endproc

; show_error(what, -errno)
proc show_error, what, err
    uses rbx
    mov rdi, [err]
    neg rdi
    call nk_errno_str
    sprint titlebuf, 4200, "%s: %s", qword [what], rax
    invoke gtk_message_dialog_new, qword [window], GTK_DIALOG_MODAL, GTK_MESSAGE_ERROR, GTK_BUTTONS_OK, "%s", titlebuf
    mov rbx, rax
    invoke gtk_dialog_run, rbx
    invoke gtk_widget_destroy, rbx
endproc

; ok_to_discard() -> rax = 1 if there are no unsaved changes or the user
; agrees to lose them
proc ok_to_discard
    uses rbx
    invoke doc_modified
    .if rax == 0
        return 1
    .endif
    invoke gtk_message_dialog_new, qword [window], GTK_DIALOG_MODAL, GTK_MESSAGE_QUESTION, GTK_BUTTONS_YES_NO, "Discard unsaved changes?"
    mov rbx, rax
    invoke gtk_dialog_run, rbx
    push rax
    invoke gtk_widget_destroy, rbx
    pop rax
    .if eax == GTK_RESPONSE_YES
        return 1
    .endif
    return 0
endproc

; choose_file(action) -> rax = file name (g_free it) or 0 if cancelled
proc choose_file, action
    uses rbx, r12
    xor r12d, r12d
    .if qword [action] == GTK_FILE_CHOOSER_ACTION_SAVE
        invoke gtk_file_chooser_native_new, "Save As", qword [window], GTK_FILE_CHOOSER_ACTION_SAVE, "_Save", "_Cancel"
        mov rbx, rax
        invoke gtk_file_chooser_set_do_overwrite_confirmation, rbx, TRUE
    .else
        invoke gtk_file_chooser_native_new, "Open", qword [window], GTK_FILE_CHOOSER_ACTION_OPEN, "_Open", "_Cancel"
        mov rbx, rax
    .endif
    invoke gtk_native_dialog_run, rbx
    .if eax == GTK_RESPONSE_ACCEPT
        invoke gtk_file_chooser_get_filename, rbx
        mov r12, rax
    .endif
    invoke g_object_unref, rbx
    return r12
endproc

; ---- commands -------------------------------------------------------------
proc cmd_new
    invoke ok_to_discard
    .if rax
        invoke doc_clear
    .endif
endproc

proc cmd_open
    uses rbx
    invoke ok_to_discard
    .if rax == 0
        return 0
    .endif
    invoke choose_file, GTK_FILE_CHOOSER_ACTION_OPEN
    .if rax != 0
        mov rbx, rax
        invoke doc_load, rbx
        .if rax < 0
            invoke show_error, "Cannot open the file", rax
        .endif
        invoke g_free, rbx
    .endif
endproc

proc cmd_save_as
    uses rbx
    invoke choose_file, GTK_FILE_CHOOSER_ACTION_SAVE
    .if rax != 0
        mov rbx, rax
        invoke doc_save, rbx
        .if rax < 0
            invoke show_error, "Cannot save the file", rax
        .endif
        invoke g_free, rbx
    .endif
endproc

proc cmd_save
    .if byte [path] == 0
        invoke cmd_save_as
    .else
        invoke doc_save, path
        .if rax < 0
            invoke show_error, "Cannot save the file", rax
        .endif
    .endif
endproc

proc cmd_quit
    invoke ok_to_discard
    .if rax
        invoke gtk_main_quit
    .endif
endproc

; ---- signal handlers ----------------------------------------------------------
; buttons: void handler(GtkButton*, gpointer); our commands ignore both
; "delete-event" (window close button): return TRUE to keep the window
proc on_delete
    invoke ok_to_discard
    .if rax
        invoke gtk_main_quit
        return FALSE
    .endif
    return TRUE
endproc

; "key-press-event": Ctrl+N/O/S/Q (Ctrl+Shift+S = Save As)
proc on_key, widget, event
    uses rbx
    mov rbx, [event]
    mov eax, [rbx + gdk_key_state]
    test eax, GDK_CONTROL_MASK
    .if zero
        return FALSE                ; not ours: let GTK handle it
    .endif
    mov ecx, [rbx + gdk_key_keyval]
    .if ecx == 'n'
        invoke cmd_new
    .elseif ecx == 'o'
        invoke cmd_open
    .elseif ecx == 's'
        invoke cmd_save
    .elseif ecx == 'S'
        invoke cmd_save_as
    .elseif ecx == 'q'
        invoke cmd_quit
    .else
        return FALSE
    .endif
    return TRUE
endproc

; "modified-changed" on the buffer
proc on_modified
    invoke update_title
endproc

; add_button(box, label, handler)
proc add_button, box, label, handler
    uses rbx
    invoke gtk_button_new_with_label, qword [label]
    mov rbx, rax
    g_signal_connect rbx, "clicked", qword [handler], 0
    invoke gtk_box_pack_start, qword [box], rbx, FALSE, FALSE, 0
endproc

proc main
    uses rbx, r12, r13
    args_init_main                  ; (argc, argv, envp still in rdi, rsi, rdx)
    crash_report
    invoke gtk_init, 0, 0

    invoke gtk_window_new, GTK_WINDOW_TOPLEVEL
    mov [window], rax
    invoke gtk_window_set_default_size, qword [window], 720, 520
    g_signal_connect qword [window], "delete-event", on_delete, 0
    g_signal_connect qword [window], "key-press-event", on_key, 0

    invoke gtk_box_new, GTK_ORIENTATION_VERTICAL, 0
    mov rbx, rax                    ; rbx = vbox
    invoke gtk_container_add, qword [window], rbx

    invoke gtk_box_new, GTK_ORIENTATION_HORIZONTAL, 4
    mov r12, rax                    ; r12 = toolbar
    invoke gtk_container_set_border_width, r12, 4
    invoke add_button, r12, "New", cmd_new
    invoke add_button, r12, "Open", cmd_open
    invoke add_button, r12, "Save", cmd_save
    invoke add_button, r12, "Save As", cmd_save_as
    invoke gtk_box_pack_start, rbx, r12, FALSE, FALSE, 0

    invoke gtk_scrolled_window_new, 0, 0
    mov r12, rax
    invoke gtk_widget_set_vexpand, r12, TRUE
    invoke gtk_box_pack_start, rbx, r12, TRUE, TRUE, 0
    invoke gtk_text_view_new
    mov r13, rax                    ; r13 = text view
    invoke gtk_text_view_set_monospace, r13, TRUE
    invoke gtk_text_view_set_wrap_mode, r13, GTK_WRAP_WORD
    invoke gtk_text_view_set_left_margin, r13, 6
    invoke gtk_container_add, r12, r13
    invoke gtk_text_view_get_buffer, r13
    mov [buffer], rax
    g_signal_connect qword [buffer], "modified-changed", on_modified, 0

    invoke doc_clear
    arg 1
    .if rax != 0
        mov r12, rax
        invoke doc_load, r12
        .if rax == -ENOENT
            str_copy path, r12, 4096    ; a new file: save will create it
            invoke update_title
        .elseif rax < 0
            invoke show_error, "Cannot open the file", rax
        .endif
    .endif

    invoke gtk_widget_show_all, qword [window]
    invoke gtk_widget_grab_focus, r13
    invoke gtk_main
    return 0
endproc

section .rodata
untitled: db "Untitled", 0
