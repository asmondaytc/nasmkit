; must NOT assemble: the macro's pushes move rsp, so rsp-based arguments lie
%include "io.inc"
section .text
global _start
_start:
    print_udec qword [rsp+8]
    sys_exit 0
