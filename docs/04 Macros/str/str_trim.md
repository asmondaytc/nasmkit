---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_trim

Find the part of a string without leading and trailing blanks, without changing the string: `rax` = start, `rdx` = length.

## Syntax
```nasm
str_trim S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of a NUL-terminated string | label, register, `qword [mem]` |

## Result
- `rax` = address of the first byte that is not blank.
- `rdx` = number of bytes up to and including the last non-blank byte.
- Blanks are space, tab, newline, carriage return, vertical tab and form feed.
- For an empty or all-blank string: `rdx` = 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_trim.asm - strip blanks without changing the string
%include "str.inc"
%include "fmt.inc"

cstr padded, "  	  some text  ", 10
cstr blank,  "   "

section .text
global _start
_start:
    str_trim padded
    print "[%S] length %d\n", rax, rdx, rdx
    str_trim blank
    print "[%S] length %d\n", rax, rdx, rdx
    sys_exit 0
```
```text
[some text] length 9
[] length 0
```

## Notes
- **The string is not changed** and no zero is written after the trimmed part. Use the pointer and length together: `%S` in [[print]], [[sys_write]], [[mem_eq]], or [[str_copy]] with `SIZE` = `rdx + 1` to get a separate terminated copy.
- Because nothing is written, it works on read-only [[cstr]] text too.
- `rdx` is overwritten by the next library call or print; save the pair in callee-saved registers if you need it later.

## Under the hood
[[nk_str_trim]] skips blanks from the start, measures the rest with [[nk_strlen]], then backs up over blanks at the end.

## See also
- [[next_token]], [[str_copy]], [[print]]
- [[Strings - Length vs NUL-terminated]], [[str.inc]]
