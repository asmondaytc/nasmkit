; todo.inc - shared definitions for the todo app
;
; The interface of each source file: functions are declared extern here and
; this header is included by every file, including the one that defines them
; (NASM then makes the definitions global by itself).

%ifndef TODO_INC
%define TODO_INC

%include "vec.inc"

; one to-do item (stored in a vec)
struc Item
  .text: resq 1                 ; NUL-terminated text (heap block)
  .done: resq 1                 ; 0 or 1
endstruc

; ---- list.asm: the data -----------------------------------------------------
extern items                    ; Vec of Item
extern list_load                ; list_load(path) -> rax = 0 or -errno
extern list_save                ; list_save(path) -> rax = 0 or -errno
extern list_add                 ; list_add(text, len)
extern list_delete              ; list_delete(index)
extern list_toggle              ; list_toggle(index)
extern list_swap                ; list_swap(index_a, index_b)
extern list_count_done          ; -> rax = number of done items

; ---- ui.asm: the screen -----------------------------------------------------
extern ui_run                   ; ui_run(path) - interactive loop until 'q'

%endif
