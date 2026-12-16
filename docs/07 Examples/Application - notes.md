---
tags: [example, application]
---
# Application - notes

A small GTK 3 text editor in about 350 lines of assembly over two source files: a text view in a scrolled window, New / Open / Save / Save As buttons and Ctrl+N/O/S/Q shortcuts, the desktop's own file dialogs, a title that shows the file name and a `*` for unsaved changes, and a question before unsaved changes are thrown away.

## Using it
```text
notes [FILE]        open FILE (a name that does not exist yet is saved there)
```
| Key | Action |
|---|---|
| Ctrl+N | new, empty document (asks first if there are unsaved changes) |
| Ctrl+O | open a file |
| Ctrl+S | save (asks for a name if the document has none) |
| Ctrl+Shift+S | save under a new name |
| Ctrl+Q, or the window's close button | quit (asks first if there are unsaved changes) |

## Building and running
```sh
nkbuild apps/notes             # -> apps/notes/build/notes (gcc, gtk+-3.0)
apps/notes/build/notes ~/todo.txt
```
nkbuild sees `%include "gtk.inc"` and `global main`, so it links with gcc and GTK (see [[Building with nkbuild#Linking rules]]).

## How it is organised
```text
apps/notes/
  nkproject
  include/notes.inc    shared symbols (extern)
  src/doc.asm          the document: load, save, clear, "modified?"
  src/main.asm         the window, the commands, the signal handlers
```
```nasm
; notes.inc - shared interface of the notes app

%ifndef NOTES_INC
%define NOTES_INC

; ---- doc.asm: the document (text buffer + file name) -----------------------
extern buffer                   ; GtkTextBuffer* of the text view
extern path                     ; current file name, "" = untitled (4096 bytes)
extern doc_load                 ; doc_load(filename) -> rax = 0 or -errno
extern doc_save                 ; doc_save(filename) -> rax = 0 or -errno
extern doc_clear                ; doc_clear() - empty, untitled, unmodified
extern doc_modified             ; doc_modified() -> rax = 1 if unsaved changes

; ---- main.asm: the window -----------------------------------------------------
extern window                   ; GtkWidget* of the main window
extern update_title             ; update_title() - "name * - notes"

%endif
```

## The document: doc.asm
The text lives in GTK's `GtkTextBuffer`. Loading reads the file with [[read_file]] and hands it to the buffer; the buffer's *modified* flag is cleared, so the title loses its `*`:
```nasm
proc doc_load, filename
    uses rbx, r12
    read_file qword [filename]
    jerr .ret
    mov rbx, rax                    ; text (NUL-terminated)
    mov r12, rdx                    ; length
    invoke gtk_text_buffer_set_text, qword [buffer], rbx, r12
    free_file rbx
    str_copy path, qword [filename], 4096
    invoke gtk_text_buffer_set_modified, qword [buffer], FALSE
    invoke update_title
    xor eax, eax
.ret:
endproc
```

Saving gets the whole text out of the buffer. `gtk_text_buffer_get_bounds` fills two `GtkTextIter` structs, which are just 80-byte blocks reserved in `.bss` (`GTK_TEXT_ITER_SIZE`); the text GTK returns must be released with `g_free`:
```nasm
proc doc_save, filename
    uses rbx, r12
    invoke gtk_text_buffer_get_bounds, qword [buffer], iter_start, iter_end
    invoke gtk_text_buffer_get_text, qword [buffer], iter_start, iter_end, FALSE
    mov rbx, rax                    ; UTF-8 text, owned by us (g_free)
    strlen rbx
    write_file qword [filename], rbx, rax
    mov r12, rax                    ; 0 or -errno
    invoke g_free, rbx
    .if r12 == 0
        str_copy path, qword [filename], 4096
        invoke gtk_text_buffer_set_modified, qword [buffer], FALSE
        invoke update_title
    .endif
    return r12
endproc
```

## The window: main.asm
`main` is a [[proc]] (GTK calls into C-ABI functions, and a proc is one). It builds the window from boxes, buttons and a text view in a scrolled window, connects the signals with [[g_signal_connect]], and runs `gtk_main`:
```nasm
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
```

Buttons share one helper. A string literal like `"New"` can be passed straight to the macro: it becomes a pointer to text in `.rodata` (see [[How Macro Arguments Are Passed#String literals]]):
```nasm
proc add_button, box, label, handler
    uses rbx
    invoke gtk_button_new_with_label, qword [label]
    mov rbx, rax
    g_signal_connect rbx, "clicked", qword [handler], 0
    invoke gtk_box_pack_start, qword [box], rbx, FALSE, FALSE, 0
endproc
```

Keyboard shortcuts come from the window's `key-press-event`. The handler reads the modifier state and the key value out of the `GdkEventKey` at the offsets `gdk_key_state` and `gdk_key_keyval` (checked against the C headers; see [[GTK and GDK Constants#Key events]]). Returning `FALSE` lets GTK handle keys that are not shortcuts, so typing still works:
```nasm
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
```

Before anything would throw away changes, `ok_to_discard` asks with a modal message dialog. `gtk_message_dialog_new` is variadic, which [[invoke]] handles (it sets `al = 0`):
```nasm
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
```

The file dialogs are `GtkFileChooserNative`: the desktop's own Open / Save window, with overwrite confirmation for Save:
```nasm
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
```

The title is rebuilt whenever the buffer's modified flag changes (the `modified-changed` signal) and after loading or saving; it shows only the file's base name, found by scanning for the last `/` with [[str_find]]:
```nasm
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
```

## How it is tested
A GUI cannot be clicked in a test, but its functions can be called. `make test` runs it under gdb (when a display is available): it stops at `gtk_main` with a file loaded, inserts text into the buffer, checks that the title gained a `*`, calls `doc_save` to a new file, checks the new title and the file contents (see [[Running the Tests]] and [[Debugging with edb and gdb]]). The dialogs themselves (Open, Save As, the discard question) need a person.

## Things worth noticing
- `main` calls [[crash_report]] first: a crash in the editor's own code prints file, line and callers.
- Everything GTK hands out is released: `g_free` for strings, `g_object_unref` for the file dialog, `gtk_widget_destroy` for message dialogs.
- Errors from the file layer arrive as `-errno`; `show_error` turns them into a dialog with `nk_errno_str`.
- Values needed across GTK calls are in `rbx`, `r12`, `r13` (saved with [[uses]]); GTK, like every C library, may change `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`.

## Ideas for extending it
- A status bar with the line and column (`mark-set` signal on the buffer).
- Find: a `GtkSearchEntry` and `gtk_text_iter_forward_search`.
- Recent files, stored with [[write_file]] in `$HOME`.

## See also
- [[gtk.inc]], [[Recipe - GTK Application]], [[GTK and GDK Constants]]
- [[Multi-file Projects]], [[Application - todo]]
