---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_le

Check in a test that A is less than or equal to B, as signed numbers. If it does not hold, the test fails, and the runner prints the file, the line, the check as you wrote it and both values; the test goes on with its next line.

## Syntax
```nasm
expect_le A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check, usually a result | register, immediate, label, `qword [mem]` |
| `B` | what it is compared with | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A <= B (signed)`.
- Failing: in the runner's output, `FILE:LINE: failed: expect_le A, B`, then `left:` (`A`) and `right:` (`B`), each in decimal and hexadecimal; the test's failure count goes up, which makes the test `FAIL`.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_le_test.asm - expect_le: at most
%include "test.inc"
%include "time.inc"

testcase "the clock does not go back"
    time_mono
    mov rbx, rax
    time_mono
    expect_le rbx, rax
endtest
```
```text
$ nk test t_le_test.asm
== t_le_test.asm
  PASS  the clock does not go back
1 test: 1 passed, 0 failed
$ echo $?
0
```

## Notes
- Only inside a [[testcase]] ... [[endtest]] block (it counts a failure for the test that is running).
- Because the check keeps every register, a test can go on using `rax` after it: write the checks between the steps of your code without saving anything first.

## See also
- [[test.inc]], [[testcase]], [[expect_eq]], [[expect_ne]], [[expect_lt]], [[expect_gt]], [[expect_ge]], [[expect_ult]], [[expect_ule]], [[expect_true]], [[expect_str]], [[expect_mem]]
