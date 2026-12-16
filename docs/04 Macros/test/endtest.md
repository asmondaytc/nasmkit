---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# endtest

End a test started with [[testcase]].

## Syntax
```nasm
endtest
```

## Parameters
None.

## Result
- Ends the test started by [[testcase]] (like [[endproc]]: the stack frame is closed and the test returns to the runner).

## Registers
- **Clobbers:** like [[endproc]]
- **Preserves:** rbx, rbp, r12–r15 (restored for the runner)

## Example
```nasm
; t_end_test.asm - a test can end early with return
%include "test.inc"
%include "file.inc"

testcase "read_file on a missing file"
    read_file "/no/such/file"
    expect_lt rax, 0
    .if rax < 0
        return                          ; nothing to free
    .endif
    free_file rax
endtest
```
```text
$ nk test t_end_test.asm
== t_end_test.asm
  PASS  read_file on a missing file
1 test: 1 passed, 0 failed
$ echo $?
0
```

## Notes
- `return` inside a test ends it early, like in any [[proc]].

## See also
- [[testcase]], [[test.inc]]
