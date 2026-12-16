---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_ult

Check in a test that A is less than B, as unsigned numbers (sizes, addresses: -1 is the largest). If it does not hold, the test fails, and the runner prints the file, the line, the check as you wrote it and both values; the test goes on with its next line.

## Syntax
```nasm
expect_ult A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check, usually a result | register, immediate, label, `qword [mem]` |
| `B` | what it is compared with | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A < B (unsigned)`.
- Failing: in the runner's output, `FILE:LINE: failed: expect_ult A, B`, then `left:` (`A`) and `right:` (`B`), each in decimal and hexadecimal; the test's failure count goes up, which makes the test `FAIL`.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_ult_test.asm - expect_ult: an index in range (unsigned: a
; negative index is a huge number and fails too)
%include "test.inc"

testcase "the index is inside the table"
    mov rax, 3
    expect_ult rax, 8
    mov rax, -1
    expect_ult rax, 8
endtest
```
```text
$ nk test t_ult_test.asm
== t_ult_test.asm
/home/you/asm/t_ult_test.asm:9: failed: expect_ult rax, 8
    left:  -1 (0xffffffffffffffff)
    right: 8 (0x8)
  FAIL  the index is inside the table
1 test: 0 passed, 1 failed
$ echo $?
1
```

## Notes
- Only inside a [[testcase]] ... [[endtest]] block (it counts a failure for the test that is running).
- Because the check keeps every register, a test can go on using `rax` after it: write the checks between the steps of your code without saving anything first.

## See also
- [[test.inc]], [[testcase]], [[expect_eq]], [[expect_ne]], [[expect_lt]], [[expect_le]], [[expect_gt]], [[expect_ge]], [[expect_ule]], [[expect_true]], [[expect_str]], [[expect_mem]]
