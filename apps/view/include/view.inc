; view.inc - shared declarations of the view program (a file viewer)
%include "ncurses.inc"
%include "fmt.inc"
%include "vec.inc"
%include "str.inc"
%include "file.inc"

; one line of the file: a NUL-terminated string inside the file's buffer
struc Line
    .ptr: resq 1
    .len: resq 1                ; bytes, without the newline (and CR)
endstruc

; color pairs
%define PAIR_STATUS 1
%define PAIR_DIM    2
%define PAIR_MATCH  3

; text.asm
extern text_load, text_find, lines
; screen.asm
extern screen_draw, screen_prompt, text_rows
extern top, left, numbers, pattern, pattern_len, message, file_name
