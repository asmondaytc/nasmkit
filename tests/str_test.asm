; str_test.asm - str.inc; output compared with str_test.expected
%include "str.inc"
%include "fmt.inc"
%include "io.inc"
cstr hello, "hello world"
cstr world, "world"
cstr spaced, "   padded text  ", 9, 10
cstr csv, ",alpha,,beta;gamma,"
cstr delims, ",;"
cstr nums, "-1234xyz"
cstr hexs, "0xDeadBeef!"
cstr mixed, "MiXeD 123"
section .bss
buf:    resb 16
cursor: resq 1
section .text
global _start
_start:
    str_eq hello, hello
    mov rbx, rax
    str_eq hello, world
    print "eq %d %d\n", rbx, rax
    str_cmp world, hello
    mov rbx, rax
    print "cmp world>hello: %d\n", rbx
    str_find hello, world
    lea rbx, [hello]
    sub rax, rbx
    print "find offset %d\n", rax
    str_chr hello, 'o'
    print "chr: %s\n", rax
    str_starts hello, world
    mov rbx, rax
    str_ends hello, world
    print "starts %d ends %d\n", rbx, rax
    str_copy buf, hello, 16
    mov rbx, rax
    print "copy [%s] %d\n", buf, rbx
    str_copy buf, hello, 6
    mov rbx, rax
    print "copy cut [%s] %d\n", buf, rbx
    str_cat buf, world, 16
    mov rbx, rax
    print "cat [%s] %d\n", buf, rbx
    str_cat buf, hello, 16
    mov rbx, rax
    print "cat cut [%s] %d\n", buf, rbx
    str_trim spaced
    print "trim [%S]\n", rax, rdx
    lea rax, [csv]
    mov [cursor], rax
.tok:
    next_token cursor, delims
    test rax, rax
    jz .tokdone
    print "token [%S]\n", rax, rdx
    jmp .tok
.tokdone:
    parse_sdec nums
    mov rbx, rax
    print "sdec %d rest %s\n", rbx, rdx
    parse_hex hexs
    mov rbx, rax
    print "hex %x rest %s\n", rbx, rdx
    str_copy buf, mixed, 16       ; cstr strings are read-only: work on a copy
    str_upper buf
    print "upper %s\n", rax
    str_lower buf
    print "lower %s\n", rax
    mem_set buf, '*', 5
    mov byte [buf + 5], 0
    print "set %s\n", buf
    str_copy buf, hello, 16
    lea rsi, [buf]
    lea rdi, [buf + 2]
    mem_copy rdi, rsi, 5          ; overlapping, forward dst > src
    print "overlap %s\n", buf
    mem_eq hello, buf, 2
    mov rbx, rax
    mem_eq hello, buf, 4
    print "mem_eq %d %d\n", rbx, rax
    sys_exit 0
