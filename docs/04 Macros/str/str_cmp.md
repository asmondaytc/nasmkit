---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_cmp

Compare two NUL-terminated strings for ordering, like C's `strcmp`: negative, zero or positive.

## Syntax
```nasm
str_cmp A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A`, `B` | addresses of the two strings | label, register, `qword [mem]` holding a pointer |

## Result
- `rax` < 0 if `A` sorts before `B`, 0 if equal, > 0 if after.
- The value is the difference of the first two bytes that differ, compared as unsigned (0–255); a string that ends first counts its terminating 0. Use only the sign.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_cmp.asm - ordering of strings (byte values, like strcmp)
%include "str.inc"
%include "fmt.inc"

cstr apple,  "apple"
cstr banana, "banana"
cstr app,    "app"
cstr Apple,  "Apple"

section .text
global _start
_start:
    str_cmp apple, banana
    print "apple  vs banana: %d\n", rax
    str_cmp banana, apple
    print "banana vs apple : %d\n", rax
    str_cmp apple, app
    print "apple  vs app   : %d\n", rax
    str_cmp apple, apple
    print "apple  vs apple : %d\n", rax
    str_cmp Apple, apple
    print "Apple  vs apple : %d\n", rax
    sys_exit 0
```
```text
apple  vs banana: -1
banana vs apple : 1
apple  vs app   : 108
apple  vs apple : 0
Apple  vs apple : -32
```

## Notes
- Byte order, not dictionary order: every upper-case ASCII letter sorts before every lower-case one (`Apple` < `apple`), and bytes of UTF-8 characters sort after ASCII.
- After `str_cmp`, test the sign of `rax`: `test rax, rax` then `js`/`jz`/`jg`, or with [[proc.inc]] `.if rax < 0`.
- Suitable as a sort key; for `qsort` a C-callable comparator must dereference its pointer arguments first (see [[Recipe - Call Any C Function]]).

## Under the hood
[[nk_str_cmp]] walks both strings a byte at a time.

## See also
- [[str_eq]], [[mem_eq]], [[str_lower]]
- [[str.inc]]
