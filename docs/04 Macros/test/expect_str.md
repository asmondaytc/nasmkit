---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_str

Check in a test that two NUL-terminated strings are equal. If not, the test fails and the runner shows both strings in quotes.

## Syntax
```nasm
expect_str A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | address of the first NUL-terminated string | register, label, `qword [mem]`, `"literal"` |
| `B` | address of the second | register, label, `qword [mem]`, `"literal"` |

## Result
- Holds when the two strings have the same bytes (and length).
- Failing: the line, `left: "..."` and `right: "..."` in quotes (so spaces at the ends show); a 0 address prints as `(null pointer)` instead of crashing.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_str_test.asm - expect_str compares texts
%include "test.inc"
%include "fmt.inc"

testcase "sprint formats a number"
    local buf:32
    lea rbx, [buf]
    sprint rbx, 32, "%d items", 42
    expect_str rbx, "42 items"
    sprint rbx, 32, "%5d|", 7
    expect_str rbx, "7    |"
endtest
```
```text
$ nk test t_str_test.asm
== t_str_test.asm
/home/you/asm/t_str_test.asm:11: failed: expect_str rbx, "7    |"
    left:  "    7|"
    right: "7    |"
  FAIL  sprint formats a number
1 test: 0 passed, 1 failed
$ echo $?
1
```

## Notes
- Compares bytes, like [[str_eq]]: `"Abc"` and `"abc"` differ.
- For data that is not NUL-terminated, or contains NUL bytes, use [[expect_mem]].

## See also
- [[test.inc]], [[expect_mem]], [[str_eq]]
