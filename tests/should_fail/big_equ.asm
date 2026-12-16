%include "io.inc"
BIG equ 0x100000005
section .text
global _start
_start:
    print_udec BIG
    sys_exit 0
