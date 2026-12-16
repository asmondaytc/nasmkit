---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_true

Check in a test that a value is not 0 (true). If it is 0 the test fails; the runner prints the line and the value.

## Syntax
```nasm
expect_true A
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | the value to check | register, immediate, label, `qword [mem]` |

## Result
- Holds when `A` is not 0.
- Failing: `FILE:LINE: failed: expect_true A` and `value: 0 (0x0)`; the test fails and goes on.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_true_test.asm - expect_true / expect_false check a yes/no result
%include "test.inc"
%include "str.inc"

testcase "str_starts says yes and no"
    str_starts "nasmkit", "nasm"
    expect_true rax
    str_starts "nasmkit", "kit"
    expect_false rax
endtest
```
```text
$ nk test t_true_test.asm
== t_true_test.asm
  PASS  str_starts says yes and no
1 test: 1 passed, 0 failed
$ echo $?
0
```

## Notes
- For results that are 1 (or any non-zero value) for yes, like [[str_eq]], [[str_starts]], [[is_dir]]. For a C `bool` (only `al` counts), `movzx eax, al` first.

## See also
- [[test.inc]], [[expect_false]], [[expect_eq]]
