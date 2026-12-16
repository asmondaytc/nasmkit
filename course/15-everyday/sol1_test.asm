; sol1_test.asm - exercise 1: more tests for reading.asm
%include "test.inc"
%include "reading.asm"

section .bss
r1:     resb Reading_size

section .text

testcase "Celsius stays as it is"
    invoke to_celsius, 23, 'C'
    expect_eq rax, 23
endtest

testcase "-40 F is -40 C"
    invoke to_celsius, -40, 'F'
    expect_eq rax, -40
endtest

testcase "a number without a unit is not a reading"
    invoke parse_reading, "12", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest

testcase "an empty text is not a reading"
    invoke parse_reading, "", r1
    movzx eax, byte [r1 + Reading.ok]
    expect_eq rax, 0
endtest

testcase "the value of a reading"
    invoke parse_reading, "451F", r1
    expect_eq qword [r1 + Reading.value], 451
endtest
