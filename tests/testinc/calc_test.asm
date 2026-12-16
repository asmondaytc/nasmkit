; calc_test.asm - test.inc itself: passing and failing checks of every
; kind, a crash, an endless loop (tests/checks/testinc.sh compares the output)
%include "test.inc"
%include "calc.asm"

testcase "adds two numbers"
    invoke add2, 2, 3
    expect_eq rax, 5
    mov rbx, rax
    expect_eq rbx, 5
    expect_eq rax, 5
endtest

testcase "a failing check shows both values"
    invoke add2, 2, 2
    expect_eq rax, 5
    expect_ne rax, 4
    expect_str "abc", "abd"
    expect_lt rax, -1
    expect_ult rax, 3
    expect_true 0
endtest

testcase "every check that should pass"
    expect_str "hello", "hello"
    expect_mem "abcdef", "abcdef", 6
    expect_true 1
    expect_false 0
    expect_ne 1, 2
    expect_lt -2, -1
    expect_le 3, 3
    expect_gt 0, -1
    expect_ge 7, 7
    expect_ult 1, -1
    expect_ule 5, 5
endtest

testcase "memory difference"
    expect_mem "abcdef", "abcxef", 6
endtest

testcase "a crash fails only this test"
    invoke crash
endtest

testcase "an endless loop is stopped"
    .while 1
    .endw
endtest

testcase "the instruction test still works"
    xor eax, eax
    test rax, rax
    setz cl
    movzx ecx, cl
    expect_eq rcx, 1
endtest
