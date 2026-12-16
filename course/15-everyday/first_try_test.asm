; first_try_test.asm - lesson 15: tests for the procedures of first_try.asm
%include "test.inc"
%include "first_try.asm"

section .bss
r1:     resb Reading_size

section .text

testcase "parse_num reads one digit"
    invoke parse_num, "7"
    expect_eq rax, 7
endtest

testcase "parse_num reads several digits and stops at a letter"
    invoke parse_num, "451F"
    expect_eq rax, 451
endtest

testcase "a reading in Fahrenheit"
    invoke parse_reading, "98F", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 1
    movzx eax, byte [r1 + Reading.unit]
    expect_eq rax, 'F'
endtest

testcase "a word is not a reading"
    invoke parse_reading, "hot", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest
