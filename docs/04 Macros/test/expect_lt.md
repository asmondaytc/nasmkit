---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_lt

Check in a test that A is less than B, as signed numbers (-1 < 0). If it does not hold, the test fails, and the runner prints the file, the line, the check as you wrote it and both values; the test goes on with its next line.

## Syntax
```nasm
expect_lt A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check, usually a result | register, immediate, label, `qword [mem]` |
| `B` | what it is compared with | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A < B` (signed).
- Failing: in the runner's output, `FILE:LINE: failed: expect_lt A, B`, then `left:` (`A`) and `right:` (`B`), each in decimal and hexadecimal; the test's failure count goes up, which makes the test `FAIL`.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_lt_test.asm - expect_lt compares signed numbers
%include "test.inc"

testcase "-1 is less than 0 (signed)"
    mov rax, -1
    expect_lt rax, 0
endtest

testcase "but not as unsigned numbers"
    mov rax, -1
    expect_ult rax, 0
endtest
```
```text
$ nk test t_lt_test.asm
== t_lt_test.asm
  PASS  -1 is less than 0 (signed)
/home/you/asm/t_lt_test.asm:11: failed: expect_ult rax, 0
    left:  -1 (0xffffffffffffffff)
    right: 0 (0x0)
  FAIL  but not as unsigned numbers
2 tests: 1 passed, 1 failed
$ echo $?
1
```

## Notes
- Only inside a [[testcase]] ... [[endtest]] block (it counts a failure for the test that is running).
- Because the check keeps every register, a test can go on using `rax` after it: write the checks between the steps of your code without saving anything first.

## See also
- [[test.inc]], [[testcase]], [[expect_eq]], [[expect_ne]], [[expect_le]], [[expect_gt]], [[expect_ge]], [[expect_ult]], [[expect_ule]], [[expect_true]], [[expect_str]], [[expect_mem]]
