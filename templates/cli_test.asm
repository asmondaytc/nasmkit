; {{NAME}}_test.asm - tests for {{NAME}}.asm. Run them with:  nk test {{NAME}}.asm

%include "test.inc"
%include "{{NAME}}.asm"

testcase "count_lines: lines that end in a newline"
    invoke count_lines, `one\ntwo\n`, 8
    expect_eq rax, 2
endtest

testcase "count_lines: a last line without a newline counts"
    invoke count_lines, `one\ntwo`, 7
    expect_eq rax, 2
endtest

testcase "count_lines: an empty file has no lines"
    invoke count_lines, "", 0
    expect_eq rax, 0
endtest
