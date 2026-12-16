; greet.inc - interface of src/greet.asm
;
; A header declares each function with extern. Include it in every file that
; calls the functions AND in the file that defines them: NASM then makes the
; definitions global by itself (do not add "global" as well).

%ifndef GREET_INC
%define GREET_INC

extern greet                    ; greet(name) - print a greeting
extern count_chars              ; count_chars(str, char) -> rax = occurrences

%endif
