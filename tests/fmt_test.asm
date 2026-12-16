; fmt_test.asm - exercises io.inc; output compared with fmt_test.expected
%include "io.inc"

cstr digits, "12345xyz"
cstr empty,  ""
cstr str_asm,  "assembly"

section .text
global _start
_start:
    print_udec 0
    print_nl
    print_udec -1                       ; 2^64-1 as unsigned
    print_nl
    print_sdec -1
    print_nl
    mov rax, 0x8000000000000000         ; most negative
    print_sdec rax
    print_nl
    print_sdec 42
    print_nl
    print_hex 0
    print_nl
    print_hex 255
    print_nl
    print_hex 255, 8
    print_nl
    mov rax, 0xdeadbeefcafebabe
    print_hex rax, 4
    print_nl
    strlen str_asm
    print_udec rax
    print_nl
    strlen empty
    print_udec rax
    print_nl
    parse_udec digits
    mov rbx, rdx
    print_udec rax
    print_lit " rest="
    print_cstr rbx
    print_nl
    ; argument shuffling: registers passed in "wrong" order
    mov rdx, 0xab               ; value in rdx, width in rsi: both must
    mov rsi, 4                  ; cross over (-> rsi, rdx) without clobbering
    print_hex rdx, rsi
    print_nl
    ; error helpers
    sys_open digits, O_RDONLY           ; no such file
    jerr .err_ok
    print_lit "jerr failed", 10
.err_ok:
    eprint_errno
    eprint_lit 10
    mov rax, 5
    or_die "should not die"
    sys_close 999
    or_die "close"
