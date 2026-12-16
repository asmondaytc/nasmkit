; strings_inc.asm - the same kind of work with str.inc
%include "proc.inc"
%include "fmt.inc"
%include "str.inc"

section .data
cursor: dq csv
csv:    db "red,green,,blue", 0

section .bss
buf: resb 32

section .text
global _start

_start:
    str_copy buf, "Hello, World", 32        ; copy into writable memory
    str_upper buf
    print "upper: %s\n", buf
    str_find buf, "WORLD"
    lea rcx, [buf]
    sub rax, rcx
    print "WORLD starts at offset %d\n", rax
    .while 1
        next_token cursor, ","
        .break rax == 0
        print "token [%S]\n", rax, rdx      ; %S: pointer + length
    .endw
    sys_exit 0
