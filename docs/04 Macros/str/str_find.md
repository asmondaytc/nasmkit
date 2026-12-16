---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_find

Find the first occurrence of one string inside another: `rax` = its address, or 0 (C's `strstr`).

## Syntax
```nasm
str_find HAYSTACK, NEEDLE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `HAYSTACK` | address of the string to search | label, register, `qword [mem]` |
| `NEEDLE` | address of the string to look for | label, register, `qword [mem]` |

## Result
- `rax` = address in `HAYSTACK` where `NEEDLE` starts, or 0 if it does not occur. An empty `NEEDLE` matches at the start.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_find.asm - count occurrences of a word
%include "str.inc"
%include "fmt.inc"

cstr text, "the cat sat on the mat with the hat"
cstr needle, "the"

section .text
global _start
_start:
    xor r12d, r12d              ; count
    lea rbx, [text]             ; where to search from
.again:
    str_find rbx, needle
    test rax, rax
    jz .done
    inc r12
    lea rbx, [rax + 1]          ; continue after this match
    jmp .again
.done:
    print "'%s' occurs %d times\n", needle, r12
    sys_exit 0
```
```text
'the' occurs 3 times
```

## Notes
- To find every occurrence, search again from the found address + 1 (overlapping matches) or + the needle's length (separate matches).
- Case-sensitive, byte for byte.
- Simple and quadratic in the worst case (fine for lines and short texts; for megabytes of data with long needles, a smarter algorithm would be faster).

## Under the hood
[[nk_str_find]] tries every start position and compares the needle there.

## See also
- [[str_chr]], [[str_starts]], [[str_ends]]
- [[str.inc]]
