; rawtwice_test.asm - term_raw twice, then term_restore, must give back the original mode
%include "term_ansi.inc"
section .text
global _start
_start:
    term_raw
    term_raw
    term_restore
    sys_exit 0
