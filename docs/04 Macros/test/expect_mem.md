---
tags: [macro, layer/test]
layer: "[[test.inc]]"
---
# expect_mem

Check in a test that two blocks of memory hold the same bytes. If not, the test fails and the runner shows where they first differ.

## Syntax
```nasm
expect_mem A, B, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A` | address of the first block | register, label, `qword [mem]`, `"literal"` |
| `B` | address of the second | register, label, `qword [mem]`, `"literal"` |
| `N` | how many bytes to compare | register, immediate, `qword [mem]` |

## Result
- Holds when the `N` bytes at `A` and at `B` are the same (`N` = 0: always).
- Failing: the line and the first byte that differs: its offset and both values in hexadecimal.

## Registers
- **Clobbers:** nothing: every general register, the flags and the `xmm` registers are kept, whether the check passes or fails
- **Preserves:** everything

## Example
```nasm
; t_mem_test.asm - expect_mem compares bytes, NULs included
%include "test.inc"
%include "str.inc"

section .data
want: db 1, 2, 0, 4

section .bss
got: resb 4

section .text
testcase "mem_set and a byte by hand"
    mem_set got, 1, 4
    mov byte [got + 1], 2
    mov byte [got + 2], 0
    mov byte [got + 3], 4
    expect_mem got, want, 4
    mov byte [got + 2], 9
    expect_mem got, want, 4
endtest
```
```text
$ nk test t_mem_test.asm
== t_mem_test.asm
/home/you/asm/t_mem_test.asm:19: failed: expect_mem got, want, 4
    first difference at byte 2: left 0x09, right 0x00
  FAIL  mem_set and a byte by hand
1 test: 0 passed, 1 failed
$ echo $?
1
```

## Notes
- For structures, buffers, binary output: anything with a known length.

## See also
- [[test.inc]], [[expect_str]], [[mem_eq]]
