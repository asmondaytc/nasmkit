---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# testcase

Start a test: a named procedure the test runner calls. End it with [[endtest]]. In between, run your code and check its results with [[expect_eq]] and the other checks.

## Syntax
```nasm
testcase "NAME"
    ...
endtest
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | what the test checks, shown in the PASS/FAIL line and used to pick tests by name | string literal |

## Result
- A test procedure, registered for the runner (test.inc's `_start`). It is a [[proc]] without arguments: [[local]], [[uses]], [[if|.if]], [[while|.while]], [[invoke]] and [[return]] work inside it.

## Registers
- **Clobbers:** as a [[proc]]: a test may use any register; it is called by the runner, which keeps nothing it needs in them
- **Preserves:** —

## Example
```nasm
; t_test_test.asm - three tests of a small procedure
%include "test.inc"

section .text
; clamp(x, lo, hi) -> rax = x limited to lo .. hi
proc clamp, x, lo, hi
    mov rax, [x]
    .if rax < qword [lo]
        mov rax, [lo]
    .elseif rax > qword [hi]
        mov rax, [hi]
    .endif
endproc

testcase "clamp keeps a value inside"
    invoke clamp, 5, 0, 10
    expect_eq rax, 5
endtest

testcase "clamp raises a low value"
    invoke clamp, -3, 0, 10
    expect_eq rax, 0
endtest

testcase "clamp lowers a high value"
    invoke clamp, 99, 0, 10
    expect_eq rax, 10
endtest
```
```text
$ nk test t_test_test.asm
== t_test_test.asm
  PASS  clamp keeps a value inside
  PASS  clamp raises a low value
  PASS  clamp lowers a high value
3 tests: 3 passed, 0 failed
$ echo $?
0
```

## Notes
- The tests run in the order they appear (with several files: the order the linker puts them in), each in its own child process: a test cannot spoil the next one's memory, and a crash or an endless loop fails only that test (see [[test.inc#Running tests]]).
- A test passes when none of its checks failed. Code without checks only has to finish without crashing.

## See also
- [[test.inc]], [[endtest]], [[expect_eq]], [[Recipe - Test Your Code]]
