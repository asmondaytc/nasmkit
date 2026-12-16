---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_false

Check in a test that a value is 0 (false, or no error). If it is not, the test fails; the runner prints the line and the value.

## Syntax
```nasm
expect_false A
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A` is 0.
- Failing: `FILE:LINE: failed: expect_false A` and the value; the test fails and goes on.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_false_test.asm - expect_false: a check that must say no
%include "test.inc"
%include "dir.inc"

testcase "a file is not a folder"
    is_dir "/etc/hostname"
    expect_false rax
    is_dir "/etc"
    expect_true rax
endtest
```
```text
$ nk test t_false_test.asm
== t_false_test.asm
  PASS  a file is not a folder
1 test: 1 passed, 0 failed
$ echo $?
0
```

## Notes
- The same as `expect_eq A, 0`, with a shorter message.

## See also
- [[test.inc]], [[expect_true]], [[expect_eq]]
