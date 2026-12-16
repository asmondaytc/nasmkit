---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_ule

Check in a test that A is less than or equal to B, as unsigned numbers. If it does not hold, the test fails, and the runner prints the file, the line, the check as you wrote it and both values; the test goes on with its next line.

## Syntax
```nasm
expect_ule A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check, usually a result | register, immediate, label, `qword [mem]` |
| `B` | what it is compared with | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A <= B (unsigned)`.
- Failing: in the runner's output, `FILE:LINE: failed: expect_ule A, B`, then `left:` (`A`) and `right:` (`B`), each in decimal and hexadecimal; the test's failure count goes up, which makes the test `FAIL`.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_ule_test.asm - expect_ule: a length within a limit
%include "test.inc"
%include "str.inc"

testcase "the copy was cut to the buffer"
    local buf:8
    lea rbx, [buf]
    str_copy rbx, "a long text", 8
    strlen rbx
    expect_ule rax, 7
endtest
```
```text
$ nk test t_ule_test.asm
== t_ule_test.asm
  PASS  the copy was cut to the buffer
1 test: 1 passed, 0 failed
$ echo $?
0
```

## Notes
- Only inside a [[testcase]] ... [[endtest]] block (it counts a failure for the test that is running).
- Because the check keeps every register, a test can go on using `rax` after it: write the checks between the steps of your code without saving anything first.

## See also
- [[test.inc]], [[testcase]], [[expect_eq]], [[expect_ne]], [[expect_lt]], [[expect_le]], [[expect_gt]], [[expect_ge]], [[expect_ult]], [[expect_true]], [[expect_str]], [[expect_mem]]
