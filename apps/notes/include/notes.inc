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
