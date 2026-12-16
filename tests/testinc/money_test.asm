; money_test.asm - tests for a program that uses the C library (main)
%include "test.inc"
%include "money.asm"

section .bss
buf: resb 32

section .text
testcase "dollars with cents"
    invoke dollars, 1234, buf
    expect_str rax, "$12.34"
endtest

testcase "dollars below one"
    invoke dollars, 5, buf
    expect_str rax, "$0.05"
endtest

testcase "printf output comes before the PASS line"
    ccall printf, `hello from printf\n`
endtest
