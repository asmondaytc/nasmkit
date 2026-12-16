; sol2_test.asm - exercise 2: the tests written first, for sol2.asm
%include "test.inc"
%include "sol2.asm"

section .bss
r1:     resb Reading_size

section .text

testcase "a reading below zero"
    invoke parse_reading, "-5C", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 1
    expect_eq qword [r1 + Reading.value], -5
endtest

testcase "a minus sign alone is not a reading"
    invoke parse_reading, "-C", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest

testcase "readings above zero still work"
    invoke parse_reading, "98F", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 1
    expect_eq qword [r1 + Reading.value], 98
endtest
