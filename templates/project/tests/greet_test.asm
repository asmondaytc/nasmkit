; greet_test.asm - tests for src/greet.asm. Run them with:  nk test
; (nk test builds this file with the project's sources, except the one with
; the entry point, src/main.asm)

%include "test.inc"
%include "greet.inc"

testcase "count_chars counts every copy"
    invoke count_chars, "banana", 'a'
    expect_eq rax, 3
endtest

testcase "count_chars on an empty string"
    invoke count_chars, "", 'a'
    expect_eq rax, 0
endtest
