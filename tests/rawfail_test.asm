; rawfail_test.asm - fail after term_raw/alt screen/hidden cursor must undo all three
%include "term_ansi.inc"
section .text
global _start
_start:
    term_alt_screen
    term_hide_cursor
    term_raw
    fail "something broke"
