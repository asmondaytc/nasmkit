---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_eq

Check in a test that two 64-bit values are equal. If it does not hold, the test fails, and the runner prints the file, the line, the check as you wrote it and both values; the test goes on with its next line.

## Syntax
```nasm
expect_eq A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check, usually a result | register, immediate, label, `qword [mem]` |
| `B` | what it is compared with | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A == B`.
- Failing: in the runner's output, `FILE:LINE: failed: expect_eq A, B`, then `left:` (`A`) and `right:` (`B`), each in decimal and hexadecimal; the test's failure count goes up, which makes the test `FAIL`.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_eq_test.asm - expect_eq checks a result
%include "test.inc"
%include "str.inc"

testcase "strlen counts the bytes"
    strlen "hello"
    expect_eq rax, 5
endtest

testcase "a wrong expectation"
    strlen "hello"
    expect_eq rax, 4
endtest
```
```text
$ nk test t_eq_test.asm
== t_eq_test.asm
  PASS  strlen counts the bytes
/home/you/asm/t_eq_test.asm:12: failed: expect_eq rax, 4
    left:  5 (0x5)
    right: 4 (0x4)
  FAIL  a wrong expectation
2 tests: 1 passed, 1 failed
$ echo $?
1
```

## Notes
- Only inside a [[testcase]] ... [[endtest]] block (it counts a failure for the test that is running).
- Because the check keeps every register, a test can go on using `rax` after it: write the checks between the steps of your code without saving anything first.

## See also
- [[test.inc]], [[testcase]], [[expect_ne]], [[expect_lt]], [[expect_le]], [[expect_gt]], [[expect_ge]], [[expect_ult]], [[expect_ule]], [[expect_true]], [[expect_str]], [[expect_mem]]
