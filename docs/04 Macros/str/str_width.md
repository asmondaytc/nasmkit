---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_width

The number of terminal columns a NUL-terminated UTF-8 string takes: [[char_width]] of each character, added up. Use it to center text or pad a column, where [[strlen]] (bytes) would be wrong for anything but ASCII.

## Syntax
```nasm
str_width S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | a NUL-terminated UTF-8 string | register, label, string literal, `qword [mem]` |

## Result
- `rax` = the columns. Invalid bytes count as one column each (they are usually shown as `?` or `�`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; wid.asm - char_width and str_width: columns on a terminal
%include "fmt.inc"
%include "str.inc"

cstr s1, "hello"
cstr s2, "日本語"
cstr s3, "café"                         ; e + U+0301 combining accent
cstr s4, "ok 👍"

section .text
global _start
_start:
    char_width 'A'
    mov rbx, rax
    char_width 0x65E5                   ; 日
    mov r12, rax
    char_width 0x0301                   ; combining acute accent
    print "A: %d  日: %d  U+0301: %d\n", rbx, r12, rax
    str_width s1
    mov rbx, rax
    str_width s2
    mov r12, rax
    str_width s3
    mov r13, rax
    str_width s4
    print "hello %d, 日本語 %d, café %d, ok 👍 %d\n", rbx, r12, r13, rax
    ; padding to a column: strlen counts bytes, str_width counts columns
    strlen s2
    print "日本語 is %d bytes\n", rax
    sys_exit 0
```
```text
A: 1  日: 2  U+0301: 0
hello 5, 日本語 6, café 4, ok 👍 5
日本語 is 9 bytes
```

## Notes
- Tabs count 0 (they are control characters): expand them first if the text has any, as [[Application - view]] does.
- To center text in a curses window: `(columns - str_width) / 2`, with the columns from [[curses_size]].

## Under the hood
```nasm
    ; rdi = S
    call nk_str_width                   ; lib/utf8.asm
```

## See also
- [[char_width]], [[utf8_decode]], [[strlen]], [[str.inc]]
